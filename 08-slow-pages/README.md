# 08 · Every page takes five seconds

**Area:** DNS · **Level:** ★★★

## The ticket

> Since the office network was rebuilt last week, every page of the shop takes
> about five seconds to load. Always about five. Never two, never ten. The
> server is not busy, I looked at the CPU. Our hosting company says everything
> is fine on their side.

## Start

```bash
docker compose up -d --build
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The shop answers on http://127.0.0.1:8108, slowly:

```bash
curl -s -o /dev/null -w '%{time_total}s\n' http://127.0.0.1:8108/
```

## Good to know

- For every page, the `shop` asks the warehouse's `stock` service how many of
  each product are left.
- A shell on the shop server: `docker compose exec shop bash`. The usual
  network tools are installed.
- `ns1` is a machine on the office network that you cannot log into.
- `check.sh` first measures three page loads. Two more tests, about the cause,
  run once the pages are fast.

## Hints

<details>
<summary>Hint 1</summary>

The shop's log says where the time goes: `docker compose logs shop`. The stock
service's log says how long it took to answer: `docker compose logs stock`.
</details>

<details>
<summary>Hint 2</summary>

From the shop server, fetch the stock once by name and once by IP address.
Which part is slow?
</details>

<details>
<summary>Hint 3</summary>

A delay of exactly five seconds is a timeout somewhere. `cat /etc/resolv.conf`,
then put the question to each server on its own: `dig @SERVER stock.internal`
</details>

<details>
<summary>Once you know what to change: where this lab keeps it</summary>

The shop server's DNS settings are `shop/etc/resolv.conf` in this folder. At
boot they are copied to `/etc/resolv.conf` on the server, so a change made
only on the server is gone after its next restart. `127.0.0.11` is Docker's
built-in DNS server. In this lab it plays the new DNS server of the rebuilt
office network.
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
