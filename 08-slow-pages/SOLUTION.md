# 08 · Every page takes five seconds: solution

**Cause:** the first DNS server in the shop server's list, `10.210.8.53`, no
longer answers. For every name lookup the server waits five seconds for it,
then asks the second DNS server, which answers at once. The shop looks up the
stock service's name on every page.

**Fix:** take the dead DNS server out of `resolv.conf`.

## Investigation

### 1. Where do the five seconds go?

```console
$ curl -s -o /dev/null -w 'connect %{time_connect}s  first byte %{time_starttransfer}s  total %{time_total}s\n' http://127.0.0.1:8108/
connect 0.000345s  first byte 5.031645s  total 5.031697s
```

The connection is there instantly. Then the server takes five seconds to
begin its answer. The time is spent on the server, not on the way to it.

### 2. Is the server busy?

```console
$ docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}' $(docker compose ps -q)
NAME                CPU %
broken-08-ns1-1     0.00%
broken-08-shop-1    0.01%
broken-08-stock-1   0.01%
```

No. A server that is slow and idle is waiting for something.

### 3. Waiting for what?

```console
$ docker compose logs --tail 1 shop stock
stock-1  | "GET /stock" 200 in 0.000s
shop-1   | "GET /" 200 in 5.029s (stock service: 5.029s)
```

The shop spends all of its time on the call to the stock service. The stock
service says it answered in no time. Five seconds go missing between the two.

### 4. Name or network?

From the shop server, the same call twice: once by name, once by address.

```console
$ docker compose exec shop python3 -c '
import socket, time, urllib.request
t = time.monotonic(); urllib.request.urlopen("http://stock.internal:8000/stock").read()
print(f"by name:    {time.monotonic() - t:.3f}s")
ip = socket.gethostbyname("stock.internal")
t = time.monotonic(); urllib.request.urlopen(f"http://{ip}:8000/stock").read()
print(f"by address: {time.monotonic() - t:.3f}s")'
by name:    5.043s
by address: 0.008s
```

The network is fine. Turning the name into an address takes five seconds.

### 5. Ask the DNS servers

```console
$ docker compose exec shop cat /etc/resolv.conf
# DNS servers for this host.
nameserver 10.210.8.53
nameserver 127.0.0.11

$ docker compose exec shop dig stock.internal
;; communications error to 10.210.8.53#53: timed out
;; communications error to 10.210.8.53#53: timed out
;; communications error to 10.210.8.53#53: timed out

; <<>> DiG 9.20.30-1~deb13u1-Debian <<>> stock.internal
;; global options: +cmd
;; Got answer:
;; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 43328
;; flags: qr rd ra; QUERY: 1, ANSWER: 1, AUTHORITY: 0, ADDITIONAL: 0

;; QUESTION SECTION:
;stock.internal.			IN	A

;; ANSWER SECTION:
stock.internal.		600	IN	A	10.210.8.2

;; Query time: 0 msec
;; SERVER: 127.0.0.11#53(127.0.0.11) (UDP)
;; WHEN: Fri Jan 01 18:24:46 UTC 2027
;; MSG SIZE  rcvd: 62
```

`dig` shows it plainly: the first server times out, and the answer comes from
the second one (`SERVER: 127.0.0.11`) in 0 milliseconds. Each server on its
own confirms it:

```console
$ docker compose exec shop dig @10.210.8.53 stock.internal +time=2 +tries=1
;; communications error to 10.210.8.53#53: timed out

; <<>> DiG 9.20.30-1~deb13u1-Debian <<>> @10.210.8.53 stock.internal +time=2 +tries=1
; (1 server found)
;; global options: +cmd
;; no servers could be reached

$ docker compose exec shop dig @127.0.0.11 stock.internal +short
10.210.8.2
```

### 6. Why exactly five seconds, and why every time?

The server's resolver is the one in glibc, the C library of Debian, Ubuntu and
most other Linux servers. It asks the servers in `resolv.conf` in the order
they are listed. It waits for an answer before moving on to the next one, and
that wait is five seconds unless configured otherwise. It keeps no memory of
which server failed: the next lookup starts with the first server again. This
shop opens a new connection to the stock service for every page, so every
page pays the five seconds.

Not every resolver works that way. musl, the C library of Alpine Linux, asks
all listed servers at once and takes the first answer. I gave an Alpine
container on the same network the same two lines, and its lookups took 0 ms.
The dead entry is just as wrong there. It only does not show.

`10.210.8.53` was the old DNS server. When the network was rebuilt, the new
server was added to the list and the old one was never taken out. An address
that swallows the question without a word gives the resolver no error to
react to. That is why nothing fails. Everything just waits.

## Fix

Remove the line `nameserver 10.210.8.53` from `shop/etc/resolv.conf`, then
apply the file to the running server:

```console
$ docker compose exec shop sh -c 'cat /etc/shop-net/resolv.conf > /etc/resolv.conf'

$ ./check.sh
  PASS  three page loads, each under a second: 0.00s 0.00s 0.00s
  PASS  every DNS server in the shop server's list answers
  PASS  the settings the server boots from are fixed too
Fixed.

$ docker compose logs --tail 1 shop
shop-1  | "GET /" 200 in 0.001s (stock service: 0.001s)
```

No restart is needed: the very next page load used the new list. And because
the change is in the file the server boots from, it is still there after a
restart.

## Half-fixes worth knowing

I tried each of these in the lab, six page loads each:

| Change in `resolv.conf` | Page load times | |
|---|---|---|
| none | 5.04 5.02 5.02 5.02 5.03 5.02 | the fault |
| `options timeout:1` | 1.00 1.00 1.00 1.00 1.00 1.00 | every page one second too slow, forever |
| `options rotate` | 0.00 5.02 0.00 5.03 0.00 5.02 | every second page slow |
| the two lines swapped | 0.00 0.00 0.00 0.00 0.00 0.00 | fine, until the good server has a bad day and the dead one is the fallback |
| dead server removed | 0.00 0.00 0.00 0.00 0.00 0.00 | the fix |

The check measures three page loads and fails the first three rows on time
alone. Swapping the lines is the tempting one, because the pages are fast
again. That is what the second test is for:

```console
$ ./check.sh
  PASS  three page loads, each under a second: 0.00s 0.00s 0.00s
  FAIL  the shop server's list still has a DNS server that never answers: 10.210.8.53
  FAIL  shop/etc/resolv.conf, which the server boots from, still lists 10.210.8.53, so the next restart brings the fault back
Not fixed yet.
```

A line in `/etc/hosts` for `stock.internal` gets the same verdict: it makes
this one name fast and leaves every other lookup on the server five seconds
slow. The third test catches a fix made only in `/etc/resolv.conf` on the
running server, which the next boot would overwrite.

## Keeping it from happening again

- **When a DNS server is retired, search for its address** wherever servers
  keep such things: `/etc/resolv.conf`, the network configuration (netplan,
  NetworkManager), the DHCP server's settings, and `"dns"` in
  `/etc/docker/daemon.json`.
- **Measure response time, not only "up" or "down".** This shop was up the
  whole week. A monitor with a two-second limit would have reported it the
  day the network changed.
- **A delay of exactly 5, 10 or 15 seconds points at DNS.** Those are the
  resolver's timeouts. Look there first.
- On servers that run systemd-resolved, `/etc/resolv.conf` only shows
  `127.0.0.53`. The real list is in `resolvectl status`.

## How the lab stages this

`ns1` is a container at the old DNS server's address that reads every question
and never answers (`ns1/ns1.py`). Docker's own DNS server plays the new one.
The five seconds are the real timeout of the real resolver.
