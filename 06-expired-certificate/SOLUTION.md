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
Fri Jan  1 18:48:43 UTC 2027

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
-rw-r--r--    1 root     root          1271 2026-11-23 02:00:03 +0000 fullchain.pem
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

On a real server you can see that directly:
`ps -o lstart= -p $(cat /run/nginx.pid)` shows a start date older than the
certificate file. In the lab nginx started when you ran `docker compose up`,
so this one comparison does not work here.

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
  deploy_hook       = COMMAND   run after a renewal, for example to make a
                                server load the new certificate (optional)

The log is /var/log/renew-cert.log.
```

The tool can run a command after each renewal. Nothing is configured.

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
2027/01/01 18:48:45 [notice] 383#383: signal process started

$ ./check.sh
  PASS  visitors get a valid certificate
  FAIL  after a renewal, nginx still serves the previous certificate, so this will happen again
Not fixed yet.
```

The shop is back, and the cause is untouched. The second test has just
renewed the certificate again, and nginx is once more serving an older one
than the disk holds. So, as a new last line in `web/renewal/shop.lab.test.conf`:

```ini
deploy_hook       = nginx -s reload
```

```console
$ ./check.sh
  PASS  visitors get a valid certificate
  PASS  after a renewal, nginx serves the new certificate
Fixed.

$ docker compose exec web tail -n 2 /var/log/renew-cert.log
2027-01-01 18:48:52 shop.lab.test: renewed, valid until Apr  1 18:48:52 2027 GMT
2027-01-01 18:48:52 shop.lab.test: running deploy hook: nginx -s reload
```

## With certbot

The same fault and the same fix exist with the real tool:

- `certbot renew --deploy-hook "systemctl reload nginx"`, or
- an executable script in `/etc/letsencrypt/renewal-hooks/deploy/` that
  reloads the web server. Certbot runs everything in that folder after a
  successful renewal.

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

## How the lab stages this

On first boot, `web/05-stage.sh` creates the lab's certificate authority and a
certificate that ran out ten days ago, and lets nginx start with it. Then it
replaces the files with a renewed certificate dated 39 days back, and writes
the log that a hundred nights of `renew-cert` would have left. From there on,
everything you do is real.
