# 06 · The certificate expired, although it renews itself: solution

**Cause:** the renewal works. Almost six weeks ago it put a new certificate on disk.
Nobody told nginx, which keeps the certificate it loaded at start in memory.
That old one ran out ten days ago.

**Fix:** `nginx -s reload` now, and a deploy hook so that every future renewal
reloads nginx.

## Investigation

Your dates will differ from mine: the lab counts back from the day you start it.

### 1. See it fail

A browser that trusts the lab's certificate authority, played by `curl`:

```console
$ docker compose exec web cat /etc/ssl/lab/ca/ca.pem > lab-ca.pem
$ curl -sS --cacert lab-ca.pem --resolve shop.lab.test:8406:127.0.0.1 https://shop.lab.test:8406/
curl: (60) SSL certificate OpenSSL verify result: certificate has expired (10)
More details here: https://curl.se/docs/sslcerts.html

curl failed to verify the legitimacy of the server and therefore could not
establish a secure connection to it. To learn more about this situation and
how to fix it, please visit the webpage mentioned above.
```

### 2. Which certificate do visitors get?

On the server (`docker compose exec web sh`):

```console
# date -u
Fri Jan  1 19:56:57 UTC 2027

# echo | openssl s_client -connect localhost:443 -servername shop.lab.test 2>/dev/null | openssl x509 -noout -dates
notBefore=Sep 23 09:12:00 2026 GMT
notAfter=Dec 22 09:12:00 2026 GMT
```

A 90-day certificate that ended on 22 December, ten days ago.

### 3. Did the renewal stop?

```console
# grep -n renewed /var/log/renew-cert.log
61:2026-11-23 02:00:03 shop.lab.test: renewed, valid until Feb 21 02:00:03 2027 GMT

# tail -n 2 /var/log/renew-cert.log
2026-12-31 02:00:01 shop.lab.test: not due for renewal
2027-01-01 02:00:01 shop.lab.test: not due for renewal
```

No. It renewed on 23 November, the first night on which the old certificate
had fewer than 30 days left, as it should. Every night since then it has
looked and found nothing to do.

### 4. What is on disk?

```console
# openssl x509 -noout -dates -in /etc/ssl/lab/live/shop.lab.test/fullchain.pem
notBefore=Nov 23 02:00:03 2026 GMT
notAfter=Feb 21 02:00:03 2027 GMT

# ls -l --full-time /etc/ssl/lab/live/shop.lab.test/
total 8
-rw-r--r--    1 root     root          1275 2026-11-23 02:00:03 +0000 fullchain.pem
-rw-------    1 root     root           241 2026-11-23 02:00:03 +0000 privkey.pem
```

A good certificate, valid until February, has been lying there for 39 days. nginx points at exactly these files:

```console
# nginx -T 2>/dev/null | grep ssl_certificate
    ssl_certificate     /etc/ssl/lab/live/shop.lab.test/fullchain.pem;
    ssl_certificate_key /etc/ssl/lab/live/shop.lab.test/privkey.pem;
```

The file is new and the served certificate is old. nginx reads certificate
files when it starts and when it reloads. Between those moments it serves
what it has in memory. It was started before the renewal and never reloaded
after it.

On a real server you can see that directly. nginx replaces its worker
processes at every reload, so their start time is the time of the last reload:
`ps -o lstart=,cmd= --ppid "$(cat /run/nginx.pid)"`. Workers that started
before the certificate file was written have never read it. The master process
is no use for this: it keeps its start time through every reload. In the lab
nginx started when you ran `docker compose up`, so this one comparison does
not work here.

### 5. Why did nothing reload it?

```console
# cat /etc/renew-cert/renewal/shop.lab.test.conf
# Renewal settings for shop.lab.test, read by renew-cert.

domain            = shop.lab.test
cert_dir          = /etc/ssl/lab/live/shop.lab.test
renew_before_days = 30

# renew-cert --help
usage: renew-cert [--force | --help]

Renews every certificate described in /etc/renew-cert/renewal/*.conf that
runs out within its renew_before_days. With --force, renews them all now.

Settings in a .conf file:
  domain            = NAME      the certificate's host name
  cert_dir          = DIR       where privkey.pem and fullchain.pem are kept
  renew_before_days = N         renew when fewer than N days are left (default 30)
  deploy_hook       = COMMAND   run COMMAND after each renewal (optional)

The log is /var/log/renew-cert.log.
```

The tool can run a command after each renewal, which is the place to tell a
web server about its new certificate. Nothing is configured.

Why did that never show before? Because there was no "before". The log holds
exactly one renewal (step 3), and it begins the night after the first
certificate was issued:

```console
# head -n 1 /var/log/renew-cert.log
2026-09-24 02:00:01 shop.lab.test: not due for renewal
```

This was the first renewal the server ever did. The setup had never been
through a full cycle, and its first cycle is the one that failed.

## Fix

First the visitors. A reload makes nginx read the files again, and it does
not drop a single connection:

```console
$ docker compose exec web nginx -s reload
2027/01/01 19:56:58 [notice] 369#369: signal process started

$ ./check.sh
  PASS  visitors get a valid certificate
  FAIL  after the next renewal, nginx still serves the previous certificate, so this will happen again
Not fixed yet.
```

The shop is back, and the cause is untouched. The second test has just let
the nightly job renew the certificate again, and nginx is once more serving
an older one than the disk holds. So, as a new last line in
`web/renewal/shop.lab.test.conf`:

```ini
deploy_hook       = nginx -s reload
```

```console
$ ./check.sh
  PASS  visitors get a valid certificate
  PASS  after the next renewal, nginx serves the new certificate
Fixed.

$ docker compose exec web tail -n 3 /var/log/renew-cert.log
2027-01-01 19:57:04 shop.lab.test: renewed, valid until Apr  1 19:57:04 2027 GMT
2027-01-01 19:57:04 shop.lab.test: running deploy hook: nginx -s reload
2027-01-01 19:57:04 shop.lab.test: not due for renewal
```

The last line is the check running the nightly job a second time, for the
night after.

A reload in the nightly job itself (`renew-cert`, then `nginx -s reload`)
passes the check as well. I prefer the hook: it runs only when there is a new
certificate, and it sits next to the setting it belongs to.

## With certbot

Whether the real tool has this fault depends on how it was set up:

- `certbot --nginx` (or `--apache`) lets certbot manage the web server, and it
  then reloads the server by itself after every renewal.
- `certbot certonly`, with the webroot, standalone or DNS method, only fetches
  the certificate. That is the situation of this lab, and the fix is the same.
  Put an executable script that reloads the web server into
  `/etc/letsencrypt/renewal-hooks/deploy/`: certbot runs everything in that
  folder after each successful renewal. Or add
  `--deploy-hook "systemctl reload nginx"` to the `certbot renew` command that
  cron or the systemd timer runs.

## Keeping it from happening again

- **Check the certificate visitors get, from outside.** A check of the file on
  disk would have stayed green for the whole ten days. This one asks the
  server and fails when fewer than 14 days are left:

  ```sh
  echo | openssl s_client -connect shop.example.com:443 -servername shop.example.com 2>/dev/null \
      | openssl x509 -noout -checkend $((14 * 86400))
  ```

  Most uptime monitors have this built in.
- **Test the hook, not only the renewal.** Force one renewal and compare the
  served certificate with the file. The second test in `check.sh` does that.
- **Do it before the certificates get shorter.** Let's Encrypt goes from 90
  days to 64 in February 2027 and to 45 in February 2028
  ([announcement](https://letsencrypt.org/2025/12/02/from-90-to-45)). Renewals
  come more often, and one that never reaches the web server shows sooner.

## How the lab stages this

On first boot, `web/05-stage.sh` creates the lab's certificate authority and a
certificate that ran out ten days ago, and lets nginx start with it. Then it
replaces the files with a renewed certificate dated 39 days back, and writes
the log that the nightly `renew-cert` would have left since the server was
built, about a hundred lines. From there on, everything you do is real.

One thing in `renew-cert` exists only for the check: with `RENEW_CERT_FORCE=1`
in its environment it renews as if the certificate were due, so that the check
can watch a whole nightly run without waiting two months.
