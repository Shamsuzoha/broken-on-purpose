# 02 · 502 Bad Gateway since the worker was added: solution

**Cause:** nginx forwards requests to a fixed container address, `10.210.2.2`.
That used to be the app. Since the worker was added, the worker starts first
and gets that address, and the app lives at `10.210.2.3`.

**Fix:** point nginx at the service name instead, `proxy_pass http://app:8000;`,
and reload it.

## Investigation

### 1. See it fail

```console
$ curl -sI http://127.0.0.1:8102/
HTTP/1.1 502 Bad Gateway
Server: nginx/1.29.8
Date: Fri, 01 Jan 2027 19:50:38 GMT
Content-Type: text/html
Content-Length: 157
Connection: keep-alive
```

A 502 from nginx is good news about nginx: it is running, it took the
request, and it could not get an answer from the server it forwards to.

### 2. Is the app down?

```console
$ docker compose ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
SERVICE   STATUS         PORTS
app       Up 3 seconds
proxy     Up 3 seconds   127.0.0.1:8102->80/tcp
worker    Up 3 seconds

$ docker compose logs app
app-1  | shop: listening on :8000
```

All three are up, and the app is listening. It has not logged a single
request, though: nothing reaches it.

### 3. Ask nginx where it sent the request

```console
$ docker compose logs --tail 2 proxy
proxy-1  | 2027/01/01 19:50:38 [error] 20#20: *1 connect() failed (111: Connection refused) while connecting to upstream, client: 10.210.2.1, server: _, request: "HEAD / HTTP/1.1", upstream: "http://10.210.2.2:8000/", host: "127.0.0.1:8102"
proxy-1  | 10.210.2.1 - - [01/Jan/2027:19:50:38 +0000] "HEAD / HTTP/1.1" 502 0 "-" "curl/8.18.0" "-"
```

nginx tried `10.210.2.2:8000` and the connection was refused: something has
that address, and nothing there listens on port 8000.

### 4. Who has that address?

```console
$ docker network inspect broken-02_default --format '{{range .Containers}}{{printf "%-22s %s\n" .Name .IPv4Address}}{{end}}'
broken-02-app-1        10.210.2.3/24
broken-02-proxy-1      10.210.2.4/24
broken-02-worker-1     10.210.2.2/24
```

The worker. The app is one address further along. From inside the proxy
container, the app answers by name, and the address in the configuration does not:

```console
$ docker compose exec proxy curl -s http://app:8000/
{"service": "shop", "status": "ok"}

$ docker compose exec proxy curl -sS http://10.210.2.2:8000/
curl: (7) Failed to connect to 10.210.2.2 port 8000 after 0 ms: Could not connect to server

$ docker compose exec proxy getent hosts app
10.210.2.3        app  app
```

### 5. Why it worked until yesterday

`proxy/conf.d/shop.conf` contains `proxy_pass http://10.210.2.2:8000;`.

Docker gives each container the next free address when it starts. With two
services, the app started first and got `.2`. The new worker is listed as
something the app depends on, so now the worker starts first and takes `.2`.
The address in the nginx configuration was never the app's address. It was
the address of whatever starts first.

## Fix

In `proxy/conf.d/shop.conf`:

```nginx
proxy_pass http://app:8000;
```

```console
$ docker compose exec proxy nginx -t
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful

$ docker compose exec proxy nginx -s reload
2027/01/01 18:14:30 [notice] 60#60: signal process started

$ ./check.sh
  PASS  the site answers with HTTP 200
  PASS  the answer comes from the shop app
  PASS  nginx finds the app by name, not by an address that can change
Fixed.
```

### The fix that only looks like one

The quick repair is to change the address to the one the app has today,
`10.210.2.3`. The shop comes back, and the fault is still there: the next
change to the start order moves the app again. The check says so:

```console
$ ./check.sh
  PASS  the site answers with HTTP 200
  PASS  the answer comes from the shop app
  FAIL  nginx forwards to the address 10.210.2.3, which is the app's only until the containers start in another order
Not fixed yet.
```

An address in the nginx configuration is fine when the Compose file pins the
app to it with `ipv4_address`, and the check accepts that. The pinned address
has to lie outside the range Docker hands out by itself (`ip_range` on the
network sets that range). When I pinned the app to `10.210.2.2` without it,
the worker started first, was given that address, and the app failed to start
with `Address already in use`. The name is less to maintain.

## One thing the service name does not solve

nginx looks a name up once, when it loads its configuration. I tested this in
the lab: with `proxy_pass http://app:8000;` in place, I stopped the app, let
another container take its address, and started it again at a new address.
nginx answered 502 until I ran `nginx -s reload`.

With nobody at the old address it was worse. In one test the first request
hung for 60 seconds, which is nginx's default `proxy_connect_timeout`, and
came back as a 504. Every request after it took three seconds and returned 502.

Two ways to deal with that:

- Reload nginx as the last step of every deploy.
- Or make nginx look the name up again while it runs. A variable in
  `proxy_pass` forces a lookup through the `resolver`, here Docker's built-in
  DNS server:

  ```nginx
  resolver 127.0.0.11 valid=10s;
  set $shop http://app:8000;

  location / {
      proxy_pass $shop;
  }
  ```

  With this configuration nginx found the app at its new address by itself in
  my test, without a reload.

## Keeping it from happening again

- **No container addresses in configuration files.** Use service names.
- **Watch the site from outside.** An uptime monitor that fetches the front
  page every minute would have reported this on the evening of the change,
  not the next morning.
- **After a change, test through the front door.** The developer saw three
  running containers and called it fine. `curl` against the public address
  was the test that mattered.

## How the lab stages this

Nothing is arranged beyond the Compose file: the network has a fixed range so
that the addresses are the same on every machine, and the start order follows
from `depends_on`.
