# 01 · Uploads fail after the move

**Area:** file permissions · **Level:** ★☆☆

## The ticket

> We moved the shop to a new server last night and restored the data from our
> backup. The site is up, but every product photo is broken, and uploading a
> new one says "Upload failed". I looked at the uploads folder and its
> permissions look right to me.

## Start

```bash
docker compose up -d
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The shop answers on http://127.0.0.1:8101. Two requests that should work and don't:

```bash
curl -i http://127.0.0.1:8101/uploads/teapot.svg
curl -i -X PUT --data-binary 'test' http://127.0.0.1:8101/uploads/test.txt
```

## Good to know

- The shop runs in the `web` container as the user `shop`, as it did on the old
  server. `docker compose exec web bash` gives you a shell as that user;
  `docker compose exec -u root web bash` gives you a root shell.
- The photos live in `/srv/shop/data/uploads`.
- `restore` is the restore job from the night of the move. It has already run;
  its script is `shop/restore.sh`.

## Hints

<details>
<summary>Hint 1</summary>

Read the shop's log: `docker compose logs web`. Which path does it complain about?
</details>

<details>
<summary>Hint 2</summary>

To open a file, a user needs permission on every folder on the way to it, not
only on the last one.
</details>

<details>
<summary>Hint 3</summary>

`namei -l /srv/shop/data/uploads/teapot.svg` shows owner and permissions for
each step of the path.
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
```
