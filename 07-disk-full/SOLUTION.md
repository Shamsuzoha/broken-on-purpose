# 07 · The disk is full, and there is nothing to delete: solution

**Cause:** the nightly cleanup deletes the shop's access log with `rm`. The
shop has that file open and keeps writing to it. A deleted file that is still
open loses its name, not its space. After three weeks the invisible log filled
the disk.

**Fix:** empty the file through `/proc` (no restart needed), change the job so
that it empties the log in place, and tell the shop to reopen its log.

## Investigation

### 1. See it fail

```console
$ curl -si -X POST -d '{"product": "Oolong 50 g", "qty": 1}' http://127.0.0.1:8107/orders
HTTP/1.0 500 Internal Server Error
Server: shop/1.0 Python/3.12.16
Date: Fri, 01 Jan 2027 20:00:09 GMT
Content-Type: application/json
Content-Length: 39

{"error": "Could not save your order"}

$ docker compose logs --tail 1 shop
shop-1  | ERROR could not save order 18f6bda323ae17aa: [Errno 28] No space left on device
```

### 2. Full of what?

On the server (`docker compose exec shop bash`):

```console
# df -h /srv
Filesystem      Size  Used Avail Use% Mounted on
tmpfs            48M   48M     0 100% /srv

# du -sh /srv
12K	/srv

# ls -la /srv/shop/log
total 0
drwxr-xr-x 2 root root 40 Jan  1 20:00 .
drwxr-xr-x 4 root root 80 Jan  1 20:00 ..
```

`df` asks the file system how much is in use: 48 MB. `du` adds up the files
it can find: 12 KB. The client was right, there is nothing to delete. The log
folder is empty.

When `df` and `du` disagree this much, the usual reason is a file that has no
name any more. The other classic is files hidden underneath a mount point,
written into a folder before a disk was mounted over it. Nothing is mounted
inside `/srv` here, so that one is out.

It is also worth one look at `df -i`: a disk can be "full" because it has run
out of file entries (inodes) while space is left. Not here:

```console
# df -i /srv
Filesystem      Inodes IUsed   IFree IUse% Mounted on
tmpfs          4094575     8 4094567    1% /srv
```

### 3. Find the file without a name

A file disappears from its folder when it is deleted. Its contents stay on
the disk until the last program that has it open closes it. `lsof +L1` lists
open files that no folder points to any more:

```console
# lsof +L1
COMMAND PID USER FD   TYPE DEVICE SIZE/OFF NLINK NODE NAME
python    1 root 3w   REG  0,220 50319360     0    5 /srv/shop/log/access.log (deleted)
```

There are the 48 MB: the shop (process 1) holds a deleted `access.log` open
for writing. Without `lsof`, the same is visible in `/proc`:

```console
# ls -l /proc/1/fd
total 0
lrwx------ 1 root root 64 Jan  1 20:00 0 -> /dev/null
l-wx------ 1 root root 64 Jan  1 20:00 1 -> pipe:[13899062]
l-wx------ 1 root root 64 Jan  1 20:00 2 -> pipe:[13899063]
l-wx------ 1 root root 64 Jan  1 20:00 3 -> /srv/shop/log/access.log (deleted)
lrwx------ 1 root root 64 Jan  1 20:00 4 -> socket:[13889254]

# tail -n 2 /proc/1/fd/3
203.0.113.196 - - [01/Jan/2027:17:00:04 +0000] "GET / HTTP/1.1" 200 1245
203.0.113.197 - - [01/Jan/2027:17:00:
```

The file can still be read through that entry. It is the access log. Its last
line stops in the middle: that is the moment the disk ran full, three hours
ago, which is when the orders stopped.

### 4. Who deleted it?

```console
# cat /etc/cron.daily/shop-clean-logs
#!/bin/sh
# Nightly cleanup: stops the access log from filling the data disk.
rm -f /srv/shop/log/*.log
```

The job that was meant to protect the disk. On the first night after the shop
was started it removed the log's name, and on every night since it has found
nothing to remove. The shop never noticed: it opened the file once at start
and has written to it ever since. So the log was never cleaned, only hidden.

That is also why the fault took so long to show. The hidden log begins three
weeks ago:

```console
# head -n 1 /proc/1/fd/3
203.0.113.1 - - [11/Dec/2026:20:00:07 +0000] "GET / HTTP/1.1" 200 1200
```

The shop has been running since then. Each earlier restart must have closed
the hidden file of its day and given the space back, which is how a fault
like this stays out of sight for months.

## Fix

### 1. Free the space without a restart

Writing nothing into the open file empties it:

```console
# : > /proc/1/fd/3
# df -h /srv
Filesystem      Size  Used Avail Use% Mounted on
tmpfs            48M   12K   48M   1% /srv
```

Orders work again, and not one request was lost. (The shop opened its log for
appending, so it simply continues at the new end of the file.)

```console
$ ./check.sh
  PASS  an order can be placed
  FAIL  after tonight's cleanup, a deleted log file is still held open, so the disk will fill up again
Not fixed yet.
```

The check is right. The shop still writes into a file nobody can see, and the
job will hide the next one too.

### 2. Repair the cleanup job

In `shop/cron.daily/shop-clean-logs`, empty the log where it is:

```sh
for log in /srv/shop/log/*.log; do
    if [ -e "$log" ]; then
        : > "$log"
    fi
done
```

### 3. Give the log its name back

The shop reopens its log file on `SIGHUP`. That creates a fresh, visible
`access.log` and lets go of the deleted one:

```console
$ docker compose exec shop kill -HUP 1

$ docker compose exec shop ls -la /srv/shop/log
total 0
drwxr-xr-x 2 root root 60 Jan  1 20:00 .
drwxr-xr-x 4 root root 80 Jan  1 20:00 ..
-rw-r--r-- 1 root root  0 Jan  1 20:00 access.log

$ ./check.sh
  PASS  an order can be placed
  PASS  tonight's cleanup emptied the log, and no deleted file is held open on the data disk
Fixed.
```

A job that keeps `rm` and sends the shop a `SIGHUP` afterwards passes as well.
Both are sound. What matters is that the writer and the cleaner agree.

Getting rid of the job does not pass. With the cleanup deleted or switched
off, nothing hides the log any more, and nothing empties it either:

```console
$ ./check.sh
  PASS  an order can be placed
  FAIL  tonight's cleanup left the shop's log as it was, so the disk will fill up again
Not fixed yet.
```

## What about a restart?

Restarting the shop closes the file, and the space comes back. It also costs
the downtime the client asked to avoid, and the disk would be full again
three weeks later.

## Keeping it from happening again

- **Use `logrotate` instead of a hand-made job.** It knows both ways of
  rotating a log that is in use. For a program that can reopen its log, like
  this shop, `postrotate` is the one to take: the old log is renamed, the
  program is told to start a new one, and no line is lost.

  ```
  /srv/shop/log/*.log {
      daily
      rotate 14
      compress
      delaycompress
      missingok
      notifempty
      postrotate
          kill -HUP 1
      endscript
  }
  ```

  `kill -HUP 1` fits this container, where the shop is process 1. On a server
  with systemd it would be `systemctl kill -s HUP shop.service`. For a program
  that cannot reopen its log there is `copytruncate`: copy the log, then empty
  the original in place. It needs room for the copy, and lines written between
  the copy and the emptying are lost.

  I tried both in this lab with logrotate 3.22, and both pass the check. One
  thing to know: the check runs the job once and expects an empty log right
  away, so here the job has to call `logrotate --force`.

- **Alert at 80% disk usage.** The disk did not fill up today. It took three
  weeks, at a steady pace. An alert at 80% would have come four days before
  the first failed order.
- **Remember the pair `df` and `du`.** When they disagree, look for deleted
  files that are still open before anything else.

## How the lab stages this

On first boot the shop writes the access log that three busy weeks would have
produced, ending three hours ago when the disk ran full, and then runs the
cleanup job once (`shop/stage_lab.py`). The rest is real.

One difference from a real server: the data disk is a RAM disk, so restarting
the container empties it completely, orders included. On a real server a
restart would free only the deleted log.
