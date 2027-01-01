# 05 · The newest backup is three weeks old

**Area:** cron, backups · **Level:** ★★☆

## The ticket

> An order was deleted by mistake yesterday afternoon, so I went to get it
> back from the backup of the night before. The newest backup is three weeks
> old! The backup job is still there, and nobody has worked on the server
> since. Please find out why it stopped and get it running again.

## Start

```bash
docker compose up -d --build
./check.sh
```

The check fails now. It waits up to 80 seconds, so give it time. You are done
when it prints `Fixed.`

This lab has no website. Everything happens on the server:

```bash
docker compose exec shop bash
```

## Good to know

- The shop's database is the SQLite file `/srv/shop/shop.db`. Backups go to
  `/backups`.
- The backup job is `/etc/cron.d/shop-backup`. On the real server it runs at
  02:00. In the lab it runs every minute, so you never wait long.
- The job file is copied into the image from `shop/cron.d/shop-backup`. A fix
  made only on the running server is gone when the container is created again.
  A fix made only in this folder reaches the server with
  `docker compose up -d --build`. A complete fix is in both places.
- A backup you made by hand does not count. The check waits for a new
  `/backups/shop-YYYY-MM-DD.sql.gz` that appears after it has started, and
  cron has to be the one that writes it.

## Hints

<details>
<summary>Hint 1</summary>

Compare two dates: `ls -l /backups /etc/cron.d`
</details>

<details>
<summary>Hint 2</summary>

Run the job's command by hand. Then ask why cron gets a different result from
the same line.
</details>

<details>
<summary>Hint 3</summary>

Cron mails a job's output to the job's owner. Has anyone read root's mail?
`tail -n 20 /var/mail/root`
</details>

<details>
<summary>Hint 4</summary>

Look at the `Subject:` of those mails: it is the command as cron ran it.
Compare it with the line in the job file, character by character.
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
