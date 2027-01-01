# Broken on purpose

[![labs](https://github.com/Shamsuzoha/broken-on-purpose/actions/workflows/labs.yml/badge.svg)](https://github.com/Shamsuzoha/broken-on-purpose/actions/workflows/labs.yml)

Ten small servers, each one broken the way real servers break. Every lab
starts with a ticket in the client's own words. You find the fault, you fix
it, and a check script tells you whether it is really fixed.

The part of server work that tutorials skip is the hour between "the site is
down" and knowing why. These labs are for that hour. Each one comes with a
write-up of the investigation, step by step, with the commands and the output
they really gave.

## The labs

| | The ticket | Area | Level |
|---|---|---|---|
| 01 | [Uploads fail after the move](01-uploads-denied/) | file permissions | ★☆☆ |
| 02 | [502 Bad Gateway since the worker was added](02-bad-gateway/) | reverse proxy, container networking | ★☆☆ |
| 03 | ["No such file or directory", but the file is right there](03-wont-start/) | containers that do not start | ★☆☆ |
| 04 | [Too many redirects](04-redirect-loop/) | HTTPS behind a reverse proxy | ★★☆ |
| 05 | [The newest backup is three weeks old](05-silent-backups/) | cron, backups | ★★☆ |
| 06 | [The certificate expired, although it renews itself](06-expired-certificate/) | TLS certificates | ★★☆ |
| 07 | [The disk is full, and there is nothing to delete](07-disk-full/) | disk space, log files | ★★☆ |
| 08 | [Every page takes five seconds](08-slow-pages/) | DNS | ★★★ |
| 09 | [The database dies whenever the sales report runs](09-database-killed/) | PostgreSQL, memory | ★★★ |
| 10 | [The deploy hangs and the whole shop is frozen](10-frozen-deploy/) | PostgreSQL locks | ★★★ |

All ten are about the same small online shop, so nothing needs explaining
twice. They are independent: start with any of them.

## How to do a lab

```bash
git clone https://github.com/Shamsuzoha/broken-on-purpose.git
cd broken-on-purpose/01-uploads-denied

docker compose up -d --build    # start the broken server
./check.sh                      # "Not fixed yet."
```

Read the lab's `README.md`: it has the ticket and what you need to know about
the setup. Then investigate the way you would on a real server, with
`docker compose logs`, `docker compose exec`, and the files in the lab folder.
When `./check.sh` prints `Fixed.`, you are done.

```bash
docker compose down -v          # stop the lab and delete its data
git checkout -- .               # undo your edits to the lab's files
```

Each lab folder has four parts:

| File | What it is |
|---|---|
| `README.md` | The ticket, how to start, and hints that stay folded until you open them |
| `check.sh` | Tests from the outside whether the fault is fixed. It tests the cause, too: several labs fail a fix that only makes the symptom go away |
| `SOLUTION.md` | The investigation from first symptom to cause, the fix, and how to keep it from happening again |
| `solution.sh` | The fix as a script |

The last two are spoilers.

## What is real and what is staged

The faults are real. The kernel really kills the database process, nginx
really serves the expired certificate, cron really cuts the command short. No
`sleep` stands in for a slow server, and no script prints an error that the
real software would not print. The output in the write-ups is copied from a
terminal.

What a fresh container cannot have is a past. So part of each lab is staging:
on first start it dates files back, writes the log lines and mails of the last
weeks, or starts things in a fixed order. Two tools are stand-ins, because a lab has
no public domain name: in lab 06 a small script plays certbot and a home-made
certificate authority plays Let's Encrypt. Every `SOLUTION.md` ends with a
section that says exactly what was staged.

## How the labs are tested

A lab is only useful if it is broken in the way its write-up says, and fixed
by the fix it describes. `test.sh` proves both, for every lab:

1. start the lab in a temporary copy
2. run `check.sh`: it has to fail
3. run `solution.sh`
4. run `check.sh`: it has to pass

```bash
./test.sh            # all ten
./test.sh 03 07      # only these
./lint.sh            # shellcheck, and the repository's own rules
```

GitHub Actions runs both on every push and once a week. The weekly run is
there because the labs build on images of nginx, PostgreSQL, Python and
Debian that keep changing.

## Requirements

- Docker Engine 25 or newer with the Compose plugin (`docker compose`)
- `bash` and `curl`
- about 1.5 GB of disk space for the images

Tested on Linux with Docker Engine 29, and in GitHub Actions on Ubuntu 24.04.
I have not tried Docker Desktop on macOS or Windows.

The labs listen on `127.0.0.1` only, on ports 8101 to 8110, 8404 and 8406.
Lab 09 needs Docker to enforce a memory limit, which rootless Docker does not
always do.

## About

I'm Shams Uz Zoha. I fix servers and put apps online:
[shamsuzoha.me](https://shamsuzoha.me).

Found a mistake, or a fault that belongs here? Open an issue.

## License

[MIT](LICENSE)
