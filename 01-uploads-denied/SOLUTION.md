# 01 · Uploads fail after the move: solution

**Cause:** the restore created the folder `/srv/shop/data` as root, closed to
everyone else. The uploads folder inside it is fine, but the shop's user
cannot get through its parent to reach it.

**Fix:** give `/srv/shop/data` back to the shop user:
`chown shop:shop /srv/shop/data && chmod 755 /srv/shop/data`.

## Investigation

### 1. See it fail

```console
$ curl -i -X PUT --data-binary 'test' http://127.0.0.1:8101/uploads/test.txt
HTTP/1.0 500 Internal Server Error
Server: shop/1.0 Python/3.12.16
Date: Fri, 01 Jan 2027 19:49:14 GMT
Content-Type: application/json
Content-Length: 27

{"error": "Upload failed"}
```

The visitor gets no detail, which is right for a public site. The detail is in
the log:

```console
$ docker compose logs --tail 2 web
web-1  | ERROR could not save upload: [Errno 13] Permission denied: '/srv/shop/data/uploads/test.txt'
web-1  | 172.19.0.1 - - [01/Jan/2027 19:49:14] "PUT /uploads/test.txt HTTP/1.1" 500 -
```

Fetching a photo that came from the backup fails the same way
(`ERROR could not read photo: [Errno 13] Permission denied: '/srv/shop/data/uploads/teapot.svg'`),
so this is not only about writing.

### 2. Check what the client checked

```console
$ docker compose exec web id
uid=1000(shop) gid=1000(shop) groups=1000(shop)

$ docker compose exec -u root web ls -ld /srv/shop/data/uploads
drwxr-xr-x 2 shop shop 4096 Jan  1 17:31 /srv/shop/data/uploads
```

The shop runs as `shop`, and the folder belongs to `shop`. The client was
right about that folder. But I looked at it as root, and root may go anywhere.
The same question asked as the shop's user:

```console
$ docker compose exec web ls -ld /srv/shop/data/uploads
ls: cannot access '/srv/shop/data/uploads': Permission denied
```

The shop user cannot even see a folder it owns. The problem is above it.

### 3. Walk the whole path

`namei -l` prints owner and permissions for every step of a path:

```console
$ docker compose exec -u root web namei -l /srv/shop/data/uploads/teapot.svg
f: /srv/shop/data/uploads/teapot.svg
drwxr-xr-x root root /
drwxr-xr-x root root srv
drwxr-xr-x root root shop
drwx------ root root data
drwxr-xr-x shop shop uploads
-rw-r--r-- shop shop teapot.svg
```

`data` is `drwx------ root root`: only root may enter it. To reach a file, a
user needs the `x` permission on every directory on the way there. Whatever is
inside `data` is out of reach for `shop`, no matter who owns it.

### 4. Find out how it got that way

The restore script, `shop/restore.sh`:

```sh
# The backup holds customer files: keep everything we create private.
umask 077

mkdir -p /srv/shop/data
tar -xpf /var/backups/shop-data.tar -C /srv/shop/data
```

The backup holds the *contents* of the data folder. `tar`, run as root, put
those back with the owner and permissions they had on the old server. The
data folder itself is not in the archive. `mkdir` made it, as root, and
`umask 077` made it private.

## Fix

```console
$ docker compose exec -u root web sh -c 'chown shop:shop /srv/shop/data && chmod 755 /srv/shop/data'

$ ./check.sh
  PASS  a new photo can be uploaded
  PASS  the uploaded photo can be downloaded again
  PASS  a photo restored from the backup is served
  PASS  the shop still runs as its own user, not as root
  PASS  nothing in the data folder is writable by every user
Fixed.
```

Nothing has to be restarted: permissions are checked on every access.

### Two fixes that only look like one

Both make the errors go away within a minute, which is why they are so common.
The last two tests of the check are there for them.

`chmod -R 777 /srv/shop/data` lets every user on the server read, replace and
delete the customers' files:

```console
$ ./check.sh
  PASS  a new photo can be uploaded
  PASS  the uploaded photo can be downloaded again
  PASS  a photo restored from the backup is served
  PASS  the shop still runs as its own user, not as root
  FAIL  5 files or folders in /srv/shop/data are now writable by every user
Not fixed yet.
```

Running the shop as root (here: removing `user:` from `docker-compose.yml`)
works because root may go anywhere. It also means that a hole in the upload
code is now a hole in the whole server:

```console
$ ./check.sh
  PASS  a new photo can be uploaded
  PASS  the uploaded photo can be downloaded again
  PASS  a photo restored from the backup is served
  FAIL  the shop now runs as root, which hides the fault and hands a web app the whole server
  PASS  nothing in the data folder is writable by every user
Not fixed yet.
```

## Keeping it from happening again

- **Test a restore as the user the app runs as.** Root can read everything, so
  a check done as root says nothing about permissions.
  `sudo -u shop test -w /srv/shop/data/uploads && echo writable` would have
  caught this in a second.
- **Back up the folder, not only what is in it.**
  `tar -C /srv/shop -cpf shop-data.tar data` stores `data` itself, with its
  owner and permissions.
- **If a restore script tightens the umask, create the top folder explicitly:**
  `install -d -o shop -g shop -m 755 /srv/shop/data`.
- **Finish every move with a smoke test** that uploads a file and reads it
  back. This lab's `check.sh` is that test.

## How the lab stages this

The `restore` service runs `restore.sh` once, as root, into an empty volume.
Nothing else is arranged: the permissions you find are the ones that script
and `tar` really produce.
