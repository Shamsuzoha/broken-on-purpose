# 06 · The certificate expired, although it renews itself

**Area:** TLS certificates · **Level:** ★★☆

## The ticket

> Customers write that their browser warns "Your connection is not private"
> on our shop. It started about ten days ago. But the certificate renews
> itself automatically! Our developer set that up when he built this server
> three months ago. Please fix it, and please make sure it cannot happen
> again.

## Start

```bash
docker compose up -d --build
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The shop is `https://shop.lab.test:8406`, served from 127.0.0.1. To talk to it
like a browser that trusts the lab's certificate authority:

```bash
docker compose exec web cat /etc/ssl/lab/ca/ca.pem > lab-ca.pem
curl --cacert lab-ca.pem --resolve shop.lab.test:8406:127.0.0.1 https://shop.lab.test:8406/
```

## Good to know

- A lab cannot use Let's Encrypt, so two things are stand-ins: `renew-cert`
  plays the part of certbot, and a certificate authority made for the lab
  plays Let's Encrypt. nginx, cron and OpenSSL are the real ones. What
  happened before you arrived (the first certificate, three months of nightly
  runs and their log) is staged, with real files.
- Cron runs `renew-cert` every night from `/etc/periodic/daily/`. Its settings
  are in `web/renewal/` in this folder, mounted at `/etc/renew-cert/renewal/`
  on the server.
- `check.sh` has two tests. The second one asks "does it stay fixed after the
  next renewal?". To find out, it runs the nightly jobs as if the certificate
  were due again. It runs only when the first test passes.

## Hints

<details>
<summary>Hint 1</summary>

Compare the certificate nginx serves with the certificate file on disk. On the
server (`docker compose exec web sh`):

```sh
echo | openssl s_client -connect localhost:443 -servername shop.lab.test 2>/dev/null | openssl x509 -noout -dates
openssl x509 -noout -dates -in /etc/ssl/lab/live/shop.lab.test/fullchain.pem
```
</details>

<details>
<summary>Hint 2</summary>

nginx reads certificate files when it starts and when it is told to reload.
It does not notice that a file has changed.
</details>

<details>
<summary>Hint 3</summary>

`renew-cert --help` lists one setting that the renewal file does not use.
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
