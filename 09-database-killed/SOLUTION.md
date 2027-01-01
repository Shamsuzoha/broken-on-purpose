# 09 · The database dies whenever the sales report runs: solution

**Cause:** `work_mem = 2GB` on a database server that has 256 MB. The report
groups 800,000 orders by customer. With that setting PostgreSQL keeps the
whole grouping in memory and never moves it to disk, so the query grows until
the Linux kernel kills it for using too much memory. After a kill PostgreSQL
restarts all of its sessions, and that is the moment the shop is down.

**Fix:** `work_mem = 16MB`, then reload the configuration. The report then
runs in one to three seconds.

## Investigation

### 1. See it fail

```console
$ curl -s -w 'HTTP %{http_code}\n' http://127.0.0.1:8109/report
{"error": "The shop has trouble reaching its database"}
HTTP 503

$ curl -s -w 'HTTP %{http_code}\n' http://127.0.0.1:8109/
{"error": "The shop has trouble reaching its database"}
HTTP 503

$ curl -s -w 'HTTP %{http_code}\n' http://127.0.0.1:8109/
{"shop": "open", "orders_today": 2159}
HTTP 200
```

The report fails within a second, it takes the front page with it, and two
seconds later the shop is back. That matches the ticket.

### 2. What does the database say?

```console
$ docker compose logs --tail 21 db
db-1  | 2027-01-01 18:32:48.783 GMT [1] LOG:  server process (PID 66) was terminated by signal 9: Killed
db-1  | 2027-01-01 18:32:48.783 GMT [1] DETAIL:  Failed process was running:
db-1  | 	    SELECT customer,
db-1  | 	           count(*)                   AS orders,
db-1  | 	           sum(total_cents) / 100.0   AS spent,
db-1  | 	           string_agg(product, ', ')  AS products
db-1  | 	      FROM orders
db-1  | 	     GROUP BY customer
db-1  | 	     ORDER BY spent DESC
db-1  | 	     LIMIT 10
db-1  | 
db-1  | 2027-01-01 18:32:48.783 GMT [1] LOG:  terminating any other active server processes
db-1  | 2027-01-01 18:32:48.787 GMT [1] LOG:  all server processes terminated; reinitializing
db-1  | 2027-01-01 18:32:48.799 GMT [67] LOG:  database system was interrupted; last known up at 2027-01-01 18:32:47 GMT
db-1  | 2027-01-01 18:32:48.800 GMT [70] FATAL:  the database system is in recovery mode
db-1  | 2027-01-01 18:32:48.874 GMT [67] LOG:  database system was not properly shut down; automatic recovery in progress
db-1  | 2027-01-01 18:32:48.877 GMT [67] LOG:  invalid record length at 0/B845C20: expected at least 24, got 0
db-1  | 2027-01-01 18:32:48.877 GMT [67] LOG:  redo is not required
db-1  | 2027-01-01 18:32:48.882 GMT [68] LOG:  checkpoint starting: end-of-recovery immediate wait
db-1  | 2027-01-01 18:32:48.894 GMT [68] LOG:  checkpoint complete: wrote 3 buffers (0.0%); ...
db-1  | 2027-01-01 18:32:48.899 GMT [1] LOG:  database system is ready to accept connections
```

(I cut the end of the long `checkpoint complete` line.)

This explains both symptoms.

PostgreSQL did not crash on its own. One of its processes, the one that ran
the report, was killed from outside with signal 9. A process that is killed
this way cannot clean up after itself, and it may have been in the middle of
changing memory that all sessions share. PostgreSQL takes no chances: it ends
every other session, checks its data, and starts again. For that moment every
visitor gets an error. The shop's own log shows the same thing from the other
side:

```console
$ docker compose logs --tail 5 app
app-1  | ERROR database: consuming input failed: server closed the connection unexpectedly / 	This probably means the server terminated abnormally / 	before or while processing the request.
app-1  | 172.19.0.1 - - [01/Jan/2027 18:32:48] "GET /report HTTP/1.1" 503 -
app-1  | ERROR database: connection failed: connection to server at "172.19.0.2", port 5432 failed: FATAL:  the database system is in recovery mode
app-1  | 172.19.0.1 - - [01/Jan/2027 18:32:48] "GET / HTTP/1.1" 503 -
app-1  | 172.19.0.1 - - [01/Jan/2027 18:32:50] "GET / HTTP/1.1" 200 -
```

### 3. Who killed it?

Signal 9 with no human at the keyboard usually means the kernel's
out-of-memory killer. The container keeps count:

```console
$ docker compose exec db cat /sys/fs/cgroup/memory.max
268435456

$ docker compose exec db cat /sys/fs/cgroup/memory.events
low 0
high 0
max 1665
oom 1
oom_kill 1
oom_group_kill 0
sock_throttled 2
```

The limit is 256 MB, and one process has been killed for going past it
(`oom_kill 1`; the number goes up by one with every attempt at the report).
Docker knows it too, and on Linux the kernel log of the host names the victim
(`journalctl -k` may need `sudo`):

```console
$ docker inspect broken-09-db-1 --format '{{.State.OOMKilled}}'
true

$ journalctl -k | grep -E 'invoked oom-killer|out of memory'
kernel: postgres invoked oom-killer: gfp_mask=0xcc0(GFP_KERNEL), order=0, oom_score_adj=0
kernel: Memory cgroup out of memory: Killed process 1203732 (postgres) total-vm:348576kB, anon-rss:244680kB, file-rss:7228kB, shmem-rss:3704kB, UID:70 pgtables:604kB oom_score_adj:0
```

(Date and host name removed from the front of both lines.) One `postgres`
process held 239 MB of the server's 256 MB when it was killed
(`anon-rss:244680kB`).

### 4. Why does one query need so much?

```console
$ docker compose exec db psql -U postgres shop -c 'SHOW work_mem'
 work_mem 
----------
 2GB
(1 row)
```

There is the tuning. `work_mem` is easy to misread. It is not the memory of
the database, and not even the memory of one query. It is what **one sorting
or grouping step of one query** may use before PostgreSQL moves that step to
temporary files on disk. A grouping step like the one in this report may use
twice that (`hash_mem_multiplier` is 2 by default).

The plan of the report, from `psql`:

```console
shop=# EXPLAIN (COSTS OFF)
       SELECT customer, count(*) AS orders, sum(total_cents) / 100.0 AS spent,
              string_agg(product, ', ') AS products
         FROM orders GROUP BY customer ORDER BY spent DESC LIMIT 10;
                           QUERY PLAN                           
----------------------------------------------------------------
 Limit
   ->  Sort
         Sort Key: (((sum(total_cents))::numeric / 100.0)) DESC
         ->  HashAggregate
               Group Key: customer
               ->  Seq Scan on orders
(6 rows)
```

`HashAggregate` builds a table in memory with one entry per customer, and the
shop has 390,007 customers. Each entry also collects the names of everything
that customer bought. At `work_mem = 4MB`, the default, PostgreSQL would have
put most of that on disk. At 2 GB it is told it may keep everything in memory,
on a server that has an eighth of that. "Faster" was true on a machine with
more memory.

## Fix

In `db/conf/postgresql.conf`:

```ini
work_mem = 16MB
```

```console
$ docker compose exec db psql -U postgres -c 'SELECT pg_reload_conf()'
 pg_reload_conf 
----------------
 t
(1 row)

$ ./check.sh
  PASS  the sales report runs and lists the ten best customers
  PASS  no database process was killed for memory while it ran
  PASS  the front page still answers
  PASS  the database server still has its 256 MB of memory
Fixed.
```

`work_mem` can be changed while the database runs. The report now does what
it should have done all along, and the plan says so:

```console
shop=# EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF) SELECT customer, ... ;
                              QUERY PLAN                               
-----------------------------------------------------------------------
 Limit (actual rows=10 loops=1)
   ->  Sort (actual rows=10 loops=1)
         Sort Key: (((sum(total_cents))::numeric / 100.0)) DESC
         Sort Method: top-N heapsort  Memory: 45kB
         ->  HashAggregate (actual rows=390007 loops=1)
               Group Key: customer
               Batches: 129  Memory Usage: 6353kB  Disk Usage: 57272kB
               ->  Seq Scan on orders (actual rows=800000 loops=1)
 Planning Time: 1.119 ms
 Execution Time: 913.708 ms
(10 rows)
```

6 MB of memory and 57 MB of temporary files. The time varies from run to
run: five reports through the shop took between 1.1 and 3.0 seconds.

## "Why not give the database more memory?"

I tried that as well, with `mem_limit` and `memswap_limit` raised to `1g` and
`work_mem` left at 2 GB:

| Reports at the same moment | Result |
|---|---|
| 1 | works, in about a second; the grouping step used 480 MB (`Memory Usage: 491537kB`), and the container peaked at about 506 MB |
| 2 | both work; the container peaked at about 976 MB of its 1024 MB |
| 3 | all three fail with 503, and the kernel has killed again (`oom_kill 2`) |

So one report at a time works with more memory, and on a server with memory
to spare, giving the database more of it is reasonable. It does not make 2 GB
a sane value. The setting counts per step and per query, and the fault is
back as soon as three people open the report at once.

Swap is the same answer in a slower form. With `mem_limit` left at `256m` and
only `memswap_limit` raised to `1g`, which allows 768 MB of swap, nothing was
killed and the report came back, after 11 seconds. With the fix it takes one
to three. The database had pushed 290 MB into swap to get there
(`memory.swap.peak`). My swap is compressed memory (zram), not a disk, so
this is close to the best case.

The client's server has 256 MB and no swap, and the ticket is to make the
report run there. That is the last test of the check:

```console
$ ./check.sh
  PASS  the sales report runs and lists the ten best customers
  PASS  no database process was killed for memory while it ran
  PASS  the front page still answers
  FAIL  the database server's memory was changed (mem_limit or memswap_limit is no longer 256m): the fix has to work on the server as it is
Not fixed yet.
```

## Keeping it from happening again

- **Keep `work_mem` small for everyone and raise it where it is needed.** The
  report can ask for more in its own session, `SET work_mem = '64MB';`, and
  nothing else is affected.
- **Do the sum before tuning:** `work_mem` × steps per query × queries at the
  same time, plus `shared_buffers`, has to fit into the server's memory.
- **Alert on the kernel's kills.** `oom_kill` in `memory.events`, "out of
  memory" in the kernel log, or "terminated by signal 9" in the PostgreSQL
  log should each reach a person. Here it happened every night for two
  weeks.
- **After tuning, run the heaviest queries on the real server** before calling
  it done. One run of the report would have shown this.
- On a server that runs nothing but PostgreSQL, its documentation also
  recommends the kernel setting `vm.overcommit_memory = 2`. The kernel then
  refuses memory it cannot back, so a query that asks for too much is far
  more likely to get an "out of memory" error than a kill, and the other
  sessions stay up. The manual is careful about it: the setting makes a kill
  much less likely, it does not rule one out. (It counts memory for the whole
  machine, so it does not help inside a container with its own limit.)

## How the lab stages this

The orders are generated on first start, the setting is in the configuration
file, and the kill is done by the real kernel.

One thing is arranged. `docker-compose.override.yml`, which Compose reads
together with the main file, protects PostgreSQL's main process from the
out-of-memory killer (`oom_score_adj: -1000`, with `PG_OOM_ADJUST_FILE` so
that the processes running queries stay killable).
That is the setup the PostgreSQL documentation recommends on Linux. Without
it the kernel sometimes picked the main process as a second victim in my
runs. Then the whole container restarted, and the log lines and counters
shown above were gone.
