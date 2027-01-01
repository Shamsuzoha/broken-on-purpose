# 10 · The deploy hangs and the whole shop is frozen: solution

**Cause:** three parties wait in a line. The weekly report read the orders
inside a transaction and then began an upload to an accounting system that
never answers. Its transaction stays open, and with it a lock on the `orders`
table. The migration needs that table to itself and waits for the report.
Every page of the shop reads `orders` and waits behind the migration.

**Fix:** end the report's database session. The migration finishes in
milliseconds and the pages behind it are served.

## Investigation

### 1. See it fail

```console
$ curl -sS -m 5 http://127.0.0.1:8110/
curl: (28) Operation timed out after 5002 milliseconds with 0 bytes received

$ docker compose ps -a --format 'table {{.Service}}\t{{.Status}}'
SERVICE      STATUS
accounting   Up 25 seconds
app          Up 19 seconds
db           Up 24 seconds (healthy)
migrate      Up 17 seconds
report       Up 19 seconds (healthy)

$ docker compose logs migrate report
migrate-1  | migrate: applying 002_gift_note ...
report-1   | weekly-report: read 1439 orders, uploading them to accounting

$ docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}' $(docker compose ps -q)
NAME                     CPU %
broken-10-accounting-1   0.00%
broken-10-app-1          0.10%
broken-10-db-1           0.02%
broken-10-migrate-1      0.00%
broken-10-report-1       0.00%
```

Everything is running and nothing has crashed. The migration has started and
not finished. Nobody uses any CPU: nothing is working, everything is waiting.

### 2. Who is doing what in the database?

`docker compose exec db psql -U postgres shop`, then:

```console
shop=# SELECT pid, application_name AS app, state, wait_event_type AS waits_for,
              date_trunc('second', now() - xact_start) AS in_transaction,
              left(regexp_replace(query, '\s+', ' ', 'g'), 44) AS query
         FROM pg_stat_activity
        WHERE datname = 'shop' AND pid <> pg_backend_pid()
        ORDER BY xact_start;
 pid |       app        |        state        | waits_for | in_transaction |                    query                     
-----+------------------+---------------------+-----------+----------------+----------------------------------------------
  75 | weekly-report    | idle in transaction | Client    | 00:00:30       | SELECT id, customer, total_cents FROM orders
  77 | deploy-migration | active              | Lock      | 00:00:28       | ALTER TABLE orders ADD COLUMN gift_note text
  86 | shop             | active              | Lock      | 00:00:05       |  SELECT count(*), coalesce(sum(total_cents),
  87 | shop             | active              | Lock      | 00:00:03       |  SELECT count(*), coalesce(sum(total_cents),
(4 rows)
```

The migration waits for a lock. So does every page request of the shop, one
more with each visitor. One session is different: the weekly report is
`idle in transaction`. It has opened a transaction, run a query, and now the
database waits for *it* to say something.

### 3. Who waits for whom?

```console
shop=# SELECT pid, application_name AS app, pg_blocking_pids(pid) AS blocked_by
         FROM pg_stat_activity
        WHERE cardinality(pg_blocking_pids(pid)) > 0
        ORDER BY pid;
 pid |       app        | blocked_by 
-----+------------------+------------
  77 | deploy-migration | {75}
  86 | shop             | {77}
  87 | shop             | {77}
(3 rows)
```

The shop waits for the migration (77). The migration waits for the report
(75). The report waits for nobody in the database.

### 4. Why does a read block anything?

```console
shop=# SELECT l.pid, a.application_name AS app, l.mode, l.granted
         FROM pg_locks l JOIN pg_stat_activity a USING (pid)
        WHERE l.relation = 'orders'::regclass
        ORDER BY l.granted DESC, l.pid;
 pid |       app        |        mode         | granted 
-----+------------------+---------------------+---------
  75 | weekly-report    | AccessShareLock     | t
  77 | deploy-migration | AccessExclusiveLock | f
  86 | shop             | AccessShareLock     | f
  87 | shop             | AccessShareLock     | f
(4 rows)
```

A `SELECT` takes the weakest lock there is on a table, and keeps it until its
transaction ends. Readers never disturb each other. Adding a column, like
most forms of `ALTER TABLE`, needs the strongest lock, which tolerates
nobody, so it waits until the report's transaction is over.

The part that freezes the shop is the queue. Locks are handed out in order.
The shop's readers would get along fine with the report, but they arrived
after the migration and must wait behind it. A statement that takes a
millisecond can stop a site for as long as it has to wait for its lock.

### 5. What is the report waiting for?

Its log said it: `read 1439 orders, uploading them to accounting`. The code,
`app/weekly_report.py`:

```python
with psycopg.connect(DATABASE_URL, application_name="weekly-report") as conn:
    orders = conn.execute(
        "SELECT id, customer, total_cents FROM orders WHERE created_at > now() - interval '7 days'"
    ).fetchall()
    ...
    with urllib.request.urlopen(request) as response:
        print(f"weekly-report: accounting answered {response.status}", flush=True)

    conn.execute("INSERT INTO report_runs (sent_orders) VALUES (%s)", (len(orders),))
```

It reads the orders, then calls the accounting system, still inside the
transaction and without a time limit. The comment at the top of the file gives
the reason: a week must never be recorded as sent when the upload failed. A
fair goal, reached in a way that ties the database to another company's
server. Today that server accepts the connection and never answers, so the
report will wait for as long as it is allowed to, holding its lock.

## Fix

Which of the three should go? The shop's requests are innocent. Cancelling
the migration brings the shop back at once, but the deploy is then half done,
and running the migration again freezes everything again. I tried it:

```console
shop=# SELECT pg_cancel_backend(pid) FROM pg_stat_activity WHERE application_name = 'deploy-migration';

$ ./check.sh
  PASS  the shop's front page answers
  FAIL  today's migration is not applied: orders has no gift_note column
Not fixed yet.

$ docker compose logs --tail 1 migrate
migrate-1  | psql:/opt/migrate/002_gift_note.sql:2: ERROR:  canceling statement due to user request

$ docker compose up -d migrate
$ curl -sS -m 3 http://127.0.0.1:8110/
curl: (28) Operation timed out after 3002 milliseconds with 0 bytes received
```

The session to end is the report's. It has only read, so nothing is lost.

```console
shop=# SELECT pg_terminate_backend(pid)
         FROM pg_stat_activity
        WHERE application_name = 'weekly-report' AND state = 'idle in transaction';
 pg_terminate_backend 
----------------------
 t
(1 row)

$ docker compose logs --tail 2 migrate
migrate-1  | migrate: applying 002_gift_note ...
migrate-1  | migrate: 002_gift_note done

$ ./check.sh
  PASS  the shop's front page answers
  PASS  today's migration is applied: orders has its gift_note column
Fixed.
```

No restart, and the deploy goes through.

The report's process is still there, stuck in its upload. Without a database
session it cannot hold anything up any more. I stop it
(`docker compose stop report`) and leave the next run to a repaired script.

## Keeping it from happening again

Each link of the chain can be cut. I tested the first two in the lab.

- **Let the database end forgotten transactions.**

  ```sql
  ALTER DATABASE shop SET idle_in_transaction_session_timeout = '5min';
  ```

  With the limit set to 3 seconds for the test, the stuck report was gone
  three seconds after it went idle, and the log said
  `FATAL: terminating connection due to idle-in-transaction timeout`.
  The setting reaches sessions that connect from then on. Sessions that are
  already open, such as the ones a connection pool keeps, stay without a
  limit until they reconnect. `solution.sh` sets it as its last step.

- **Let migrations give up instead of queueing.** Put this at the top of every
  migration:

  ```sql
  SET lock_timeout = '3s';
  ```

  With the report stuck again, the `ALTER TABLE` failed after three seconds
  with `ERROR: canceling statement due to lock timeout`, and the shop answered
  again at once. Visitors are held up for three seconds at most. A deploy that
  fails loudly and can be retried is far better than one that silently holds
  up every visitor.

- **Fix the report.** Give the upload a time limit
  (`urlopen(request, timeout=30)`), and do not keep a transaction open while
  talking to another company's server: read and commit, upload, then record
  the run.

- **Watch for old transactions.** This query should return nothing on a
  healthy shop:

  ```sql
  SELECT pid, application_name, now() - xact_start AS age
    FROM pg_stat_activity
   WHERE state = 'idle in transaction' AND now() - xact_start > interval '5 minutes';
  ```

## How the lab stages this

Nothing is faked. `accounting` is a server that accepts connections and never
answers (`accounting/accounting.py`). The Compose file starts the migration
only after the report has read its orders, so the three arrive in the order
that causes the freeze. One line in `app/weekly_report.py` tells the lab when
that moment has come.
