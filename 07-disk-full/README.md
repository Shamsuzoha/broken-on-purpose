# 07 · The disk is full, and there is nothing to delete

**Area:** disk space, log files · **Level:** ★★☆

## The ticket

> For the last three hours customers have not been able to place orders:
> "Could not save your order". My hosting panel says the data disk is 100%
> full. I looked for something to delete, but there is almost nothing on it!
> We even have a nightly job that cleans up the logs. Please do not restart
> the shop while customers are on it if you can avoid it.

## Start

```bash
docker compose up -d --build
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The shop answers on http://127.0.0.1:8107. Placing an order:

```bash
curl -i -X POST -d '{"product": "Oolong 50 g", "qty": 1}' http://127.0.0.1:8107/orders
```

## Good to know

- The data disk is `/srv` in the `shop` container. It holds 48 MB.
- A shell on the server: `docker compose exec shop bash`.
- The shop itself is one small program, `shop/app.py`.
- The nightly jobs are in `/etc/cron.daily`. That folder is `shop/cron.daily/`
  in this lab folder, so a change you make here is live at once.
- The lab has no cron daemon. `check.sh` has two tests, and the second one
  runs tonight's cleanup job itself, to ask "does it stay fixed?". It expects
  the job to have done its work, and it runs only when the first test passes.

## Hints

<details>
<summary>Hint 1</summary>

Compare `df -h /srv` with `du -sh /srv`. They should agree, and they do not.
</details>

<details>
<summary>Hint 2</summary>

A deleted file keeps its space for as long as some program still has it open.
`lsof +L1` lists such files.
</details>

<details>
<summary>Hint 3</summary>

`/proc/PID/fd/N` is a way into a file that a program has open, even when the
file no longer has a name.
</details>

<details>
<summary>Hint 4</summary>

What does the cleanup job do to a file the shop is still writing to?
</details>

<details>
<summary>Hint 5</summary>

The first lines of `shop/app.py` say how to make the shop open its log file
again. `ps` and `lsof` are installed on the server.
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
