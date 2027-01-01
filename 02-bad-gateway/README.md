# 02 · 502 Bad Gateway since the worker was added

**Area:** reverse proxy, container networking · **Level:** ★☆☆

## The ticket

> Yesterday our developer added a background worker that sends the order
> emails. He restarted everything, said it looked fine, and left for his
> holiday. This morning the shop shows "502 Bad Gateway". Nothing else was
> changed.

## Start

```bash
docker compose up -d
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The shop should answer on http://127.0.0.1:8102:

```bash
curl -i http://127.0.0.1:8102/
```

## Good to know

- Three containers: `proxy` (nginx, the only one reachable from outside),
  `app` (the shop) and `worker` (new since yesterday).
- The nginx configuration is `proxy/conf.d/shop.conf` in this folder. It is
  mounted into the container, so edit it here and then run
  `docker compose exec proxy nginx -s reload`.

## Hints

<details>
<summary>Hint 1</summary>

`docker compose logs proxy`: nginx says exactly where it tried to send the request.
</details>

<details>
<summary>Hint 2</summary>

Which container has that address today? `docker network inspect broken-02_default`
</details>

<details>
<summary>Hint 3</summary>

A container gets the next free address when it starts. Inside a Compose
network, every service can also be reached by its name.
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
