# 09 · The database dies whenever the sales report runs

**Area:** PostgreSQL, memory · **Level:** ★★★

## The ticket

> Every night at 02:00 the shop shows an error page for a few seconds, and
> the nightly sales report has not arrived for two weeks. Yesterday my
> colleague opened "Sales report" in the office, and at that exact moment the
> whole shop was down for a few seconds. Our developer tuned the database two
> weeks ago because the report was slow. He says he only made it faster.

## Start

```bash
docker compose up -d --build
./check.sh
```

On first start the database loads 800,000 orders. That takes about 20
seconds, and until then the check asks you to wait. After that it fails. You
are done when it prints `Fixed.`

The shop answers on http://127.0.0.1:8109:

```bash
curl http://127.0.0.1:8109/          # the front page
curl http://127.0.0.1:8109/report    # the sales report
```

## Good to know

- `db` is PostgreSQL 17: `docker compose exec db psql -U postgres shop`
- The database server has 256 MB of memory and no swap (`mem_limit` and
  `memswap_limit` in `docker-compose.yml`). That is the server the client
  pays for. The fix has to work on it, and the check tests that both limits
  are still there.

## Hints

<details>
<summary>Hint 1</summary>

Open the report, then read `docker compose logs --tail 30 db`. Look for the
word "terminated".
</details>

<details>
<summary>Hint 2</summary>

Signal 9 means the process was killed from outside. Who kills a process that
uses too much memory? `docker compose exec db cat /sys/fs/cgroup/memory.events`
</details>

<details>
<summary>Hint 3</summary>

How much memory may one step of one query use? `SHOW work_mem;` Compare that
with what the server has.
</details>

<details>
<summary>Once you know what to change: where this lab keeps it</summary>

The database's settings are in `db/conf/postgresql.conf` in this folder,
mounted into the container. After editing, run
`docker compose exec db psql -U postgres -c "SELECT pg_reload_conf()"`.
A few settings need `docker compose restart db` instead.
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
