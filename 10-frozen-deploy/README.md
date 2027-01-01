# 10 · The deploy hangs and the whole shop is frozen

**Area:** PostgreSQL locks · **Level:** ★★★

## The ticket

> We started this afternoon's deploy ten minutes ago. It is stuck at
> "applying 002_gift_note", which only adds one column to one table. And
> since that moment the whole shop hangs: every page loads forever. The
> server looks idle. Should we restart the database? We would rather not
> lose the deploy.

## Start

```bash
docker compose up -d --build
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The shop should answer on http://127.0.0.1:8110. It hangs, so give `curl` a limit:

```bash
curl -m 5 http://127.0.0.1:8110/
```

## Good to know

- `db` is PostgreSQL 17: `docker compose exec db psql -U postgres shop`
- `migrate` is the first step of the deploy. It applies the SQL files in
  `migrate/` that the database has not seen yet. Its log:
  `docker compose logs migrate`. To run it again: `docker compose up -d migrate`.
- `report` is a cron job that sends last week's orders to `accounting`, the
  accounting system of another company. The report's code is
  `app/weekly_report.py`. The accounting system is not yours to log into.
- The fault counts as fixed when the shop answers **and** the migration is
  applied.

## Hints

<details>
<summary>Hint 1</summary>

Who is connected to the database, and what is each session doing?

```sql
SELECT pid, application_name, state, wait_event_type, query
  FROM pg_stat_activity WHERE datname = 'shop';
```
</details>

<details>
<summary>Hint 2</summary>

Who is waiting for whom? Follow the chain to its beginning.

```sql
SELECT pid, application_name, pg_blocking_pids(pid) AS blocked_by
  FROM pg_stat_activity WHERE cardinality(pg_blocking_pids(pid)) > 0;
```
</details>

<details>
<summary>Hint 3</summary>

One session in that list is not waiting for anything inside the database.
What is it waiting for, and what does it hold on to in the meantime?
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
```
