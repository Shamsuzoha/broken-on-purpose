# 04 · Too many redirects

**Area:** HTTPS behind a reverse proxy · **Level:** ★★☆

## The ticket

> After the security review we switched on "Force HTTPS" in the shop, as the
> report asked. Since then every browser shows ERR_TOO_MANY_REDIRECTS on every
> page. Please do not just switch it off again: the auditor will check.

## Start

```bash
docker compose up -d
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The shop should answer on https://127.0.0.1:8404. Its certificate is
self-signed, so `curl` needs `-k`:

```bash
curl -kI https://127.0.0.1:8404/
```

## Good to know

- `proxy` (nginx) handles HTTPS and passes each request on to `app` over plain
  HTTP inside the Docker network. That is the usual arrangement.
- "Force HTTPS" is `FORCE_HTTPS: "1"` for the app in `docker-compose.yml`. It
  has to stay on, and the check tests that it does.
- The nginx configuration is `proxy/conf.d/shop.conf` in this folder. Edit it
  here, then run `docker compose exec proxy nginx -s reload`.

## Hints

<details>
<summary>Hint 1</summary>

Where does the redirect point? `curl -kI https://127.0.0.1:8404/`
</details>

<details>
<summary>Hint 2</summary>

Who sends the redirect, nginx or the app behind it? Ask the app directly, from
inside the proxy container: `docker compose exec proxy curl -sI http://app:8000/`
</details>

<details>
<summary>Hint 3</summary>

The app never sees the visitor's connection, only the proxy's. How would it
know that the visitor used HTTPS?
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
