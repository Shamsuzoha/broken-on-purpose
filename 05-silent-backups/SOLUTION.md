# 05 · The newest backup is three weeks old: solution

**Cause:** three weeks ago someone improved the backup job so that the file
name carries the date: `shop-$(date +%F).sql.gz`. In a crontab line, `%` has a
special meaning: it ends the command. Cron has run half a command every night
since then, and mailed the error to a mailbox nobody reads.

**Fix:** write `\%` instead of `%` in the job file.

## Investigation

Everything here happens in a shell on the server: `docker compose exec shop bash`.
Your dates will differ from mine, and so will the number of mails: the lab
counts back from the moment you start it.

### 1. When did it stop?

```console
# date
Fri Jan  1 18:17:53 UTC 2027

# ls -l --time-style=long-iso /backups
total 4
-rw-r--r-- 1 root root 387 2026-12-11 02:00 shop.sql.gz

# ls -l --time-style=long-iso /etc/cron.d
total 4
-rw-r--r-- 1 root root 440 2026-12-11 16:42 shop-backup
```

The last backup was written on 11 December at 02:00. The job file was changed
the same day at 16:42. The job ran one last time before that change and has
produced nothing since. "Nobody has worked on the server" was not quite true.

### 2. Is cron running, and what is the job?

This server has no `ps`, so I ask `/proc` what process 1 is:

```console
# tr '\0' ' ' < /proc/1/cmdline; echo
cron -f

# tail -n 2 /etc/cron.d/shop-backup
# m h dom mon dow user command
* * * * * root sqlite3 /srv/shop/shop.db .dump | gzip > /backups/shop-$(date +%F).sql.gz
```

Cron is up. A comment at the top of the file explains the change: the job
used to overwrite one file, `shop.sql.gz`, every night. Now it should keep one
file per day.

### 3. Run the command by hand

```console
# sqlite3 /srv/shop/shop.db .dump | gzip > /tmp/shop-$(date +%F).sql.gz && ls -l /tmp/*.gz
-rw-r--r-- 1 root root 488 Jan  1 18:17 /tmp/shop-2027-01-01.sql.gz
```

It works. That is probably what the person who changed it did, too: tried the
line in a shell, saw a file, and went home. A command that works in a shell
and fails in cron means the two do not run the same thing.

### 4. What cron says about it

Cron sends whatever a job prints to the job's owner by mail. On this server,
as on many, local mail ends up in a file:

```console
# grep -c '^Subject:' /var/mail/root
21

# tail -n 14 /var/mail/root
From cron@shop Fri Jan  1 02:00:01 UTC 2027
From: root (Cron Daemon)
To: root
Subject: Cron <root@shop> sqlite3 /srv/shop/shop.db .dump | gzip > /backups/shop-$(date +
MIME-Version: 1.0
Content-Type: text/plain; charset=US-ASCII
Content-Transfer-Encoding: quoted-printable
X-Cron-Env: <SHELL=/bin/sh>
X-Cron-Env: <PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin>
X-Cron-Env: <HOME=/root>
X-Cron-Env: <LOGNAME=root>

/bin/sh: 1: Syntax error: end of file unexpected (expecting ")")
```

One mail for every night since the change. (In the lab, one more arrives every
minute, because the job runs every minute here.) The `Subject` shows the
command cron ran. It stops right after `date +`. The rest of the line is
missing.

### 5. Why the line is cut

From the crontab manual, `man 5 crontab`:

> Percent-signs (%) in the command, unless escaped with backslash (\\), will
> be changed into newline characters, and all data after the first % will be
> sent to the command as standard input.

So cron ran `... > /backups/shop-$(date +`, a command with an unclosed
bracket. The shell refused it before anything started, which is why there is
not even an empty backup file.

### 6. What it cost

```console
# zcat /backups/shop.sql.gz | grep -c '^INSERT INTO orders'
7

# sqlite3 /srv/shop/shop.db 'select count(*), max(id) from orders'
16|17

# sqlite3 /srv/shop/shop.db "select group_concat(id, ' ') from orders"
1 2 3 4 5 6 7 8 9 10 11 12 13 15 16 17
```

The backup knows 7 orders. The shop has 16 and has given out 17 order numbers.
Number 14 is the gap: the order that was deleted yesterday. It was placed long
after the last backup, so no backup has it, and nine more orders exist only in
the live database.

## Fix

Escape the percent sign, on the server and in the copy the image is built from:

```console
$ docker compose exec shop sed -i 's/date +%F/date +\\%F/' /etc/cron.d/shop-backup
$ sed -i 's/date +%F/date +\\%F/' shop/cron.d/shop-backup

$ ./check.sh
  Waiting up to 80 seconds for cron to write a backup...
  PASS  cron wrote /backups/shop-2027-01-01.sql.gz, and it is a readable dump of the database
Fixed.
```

Cron notices the changed file by itself within a minute.

A sturdier version moves the command into a script, say
`/usr/local/bin/shop-backup`, and lets cron call that. A script has no
percent-sign rule, and the thing you test by hand is the thing cron runs.

## Keeping it from happening again

The typo is not the real problem. The real problem is that backups failed for
three weeks and nobody was told.

- **Watch the result, not the job.** Alert when the newest file in `/backups`
  is older than 26 hours:
  `find /backups -name 'shop-*.sql.gz' -mmin -1560 | grep -q . || echo "backup is late"`.
  Or let the job call a check-in address after each success and alert when the
  call is missing.
- **Send cron's mail to a person.** `MAILTO=you@example.com` at the top of the
  job file, on a server that can send mail. The error was reported 21 times.
- **After changing a cron job, wait for its first real run** and look at what
  it produced.
- **Restore a backup now and then.** A backup nobody has restored is a hope,
  not a backup.

## How the lab stages this

On first boot, `shop/stage-lab.sh` creates the database, writes the old
backup and dates it three weeks back, dates the job file to that afternoon,
and puts one cron mail for every night since then into root's mailbox. Cron
itself is real, and so is every mail after those. `shop/sendmail` is a small
stand-in for a mail server: it appends each mail to `/var/mail/root`.
