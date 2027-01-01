# 04 · Too many redirects: solution

**Cause:** nginx receives the visitor over HTTPS and passes the request to the
app over plain HTTP, without saying how the visitor came in. With Force HTTPS
on, the app answers every plain-HTTP request with "go to HTTPS". The visitor
is already there, asks again, and gets the same answer.

**Fix:** have nginx pass the scheme along:
`proxy_set_header X-Forwarded-Proto $scheme;`

## Investigation

### 1. See it fail

```console
$ curl -ksI https://127.0.0.1:8404/
HTTP/1.1 301 Moved Permanently
Server: nginx/1.29.8
Date: Fri, 01 Jan 2027 18:16:03 GMT
Content-Length: 0
Connection: keep-alive
Location: https://127.0.0.1:8404/
```

I ask for `https://127.0.0.1:8404/` and am sent to `https://127.0.0.1:8404/`.
A redirect to the address I am already at can only loop, and it does, until
the client gives up:

```console
$ curl -ksSL -o /dev/null https://127.0.0.1:8404/
curl: (47) Maximum (50) redirects followed
```

### 2. Who sends the redirect?

The answer carries `Server: nginx`, but that proves little: nginx puts its own
name on whatever the app returns. The logs are clearer. Each request shows up
twice, once in each container, both times as a 301:

```console
$ docker compose logs --tail 1 proxy app
app-1  | 172.19.0.3 - - [01/Jan/2027 18:16:03] "GET / HTTP/1.1" 301 -
proxy-1  | 172.19.0.1 - - [01/Jan/2027:18:16:03 +0000] "GET / HTTP/1.1" 301 0 "-" "curl/8.18.0" "-"
```

So nginx passes the request on, and the redirect is the app's answer.

### 3. Ask the app directly

From inside the proxy container I can talk to the app the way nginx does:

```console
$ docker compose exec proxy curl -sI http://app:8000/
HTTP/1.0 301 Moved Permanently
Server: shop/1.0 Python/3.12.16
Date: Fri, 01 Jan 2027 18:16:03 GMT
Location: https://app:8000/
Content-Length: 0
```

Plain HTTP in, redirect to HTTPS out. That is Force HTTPS doing its job. The
app sits behind a proxy, so it cannot see the visitor's connection. It relies
on the proxy to report the scheme in the `X-Forwarded-Proto` header. With that
header, it serves the page:

```console
$ docker compose exec proxy curl -sI -H 'X-Forwarded-Proto: https' http://app:8000/
HTTP/1.0 200 OK
Server: shop/1.0 Python/3.12.16
Date: Fri, 01 Jan 2027 18:16:04 GMT
Content-Type: text/html; charset=utf-8
Content-Length: 62
```

### 4. Does nginx send that header?

```console
$ grep -n proxy_set_header proxy/conf.d/shop.conf
10:        proxy_set_header Host $http_host;
11:        proxy_set_header X-Real-IP $remote_addr;
12:        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
```

It does not. Nobody noticed while Force HTTPS was off, because nothing
looked at that header.

## Fix

Add one line to the `location` block in `proxy/conf.d/shop.conf`:

```nginx
proxy_set_header X-Forwarded-Proto $scheme;
```

```console
$ docker compose exec proxy nginx -t
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful

$ docker compose exec proxy nginx -s reload
2027/01/01 18:16:12 [notice] 62#62: signal process started

$ ./check.sh
  PASS  the shop page loads over HTTPS
  PASS  the app still sends plain-HTTP visitors to HTTPS
Fixed.
```

Force HTTPS stays on, as the auditor asked.

## The same loop elsewhere

- **Cloudflare.** With Cloudflare's SSL mode set to "Flexible", Cloudflare
  talks plain HTTP to your server while the visitor uses HTTPS. A server that
  redirects HTTP to HTTPS then loops in exactly this way. The fix there is the
  mode "Full (strict)", with a certificate on your own server.
- **Django** needs `SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")`
  before `SECURE_SSL_REDIRECT` works behind a proxy.
- **WordPress** behind a proxy needs a few lines in `wp-config.php` that set
  `$_SERVER['HTTPS'] = 'on'` when `X-Forwarded-Proto` says `https`.

## Keeping it from happening again

- **Forward the standard headers from the first day:** `Host`, `X-Real-IP`,
  `X-Forwarded-For` and `X-Forwarded-Proto`. The fourth was missing here.
- **Let the app trust these headers only from its own proxy.** A visitor who
  can reach the app directly could otherwise claim to be on HTTPS. In this lab
  the app's port is not published, so only the proxy can reach it.
- **Try a security setting with `curl -IL` before calling it done.** The loop
  shows on the first request.

## How the lab stages this

Nothing is arranged. The proxy creates a self-signed certificate on first
start; that is the only reason for `-k`.
