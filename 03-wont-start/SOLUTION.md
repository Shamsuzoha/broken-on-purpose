# 03 · "No such file or directory", but the file is right there: solution

**Cause:** `start.sh` was saved with Windows line endings. Every line ends in
an invisible carriage return, so the first line asks for an interpreter called
`/bin/sh` plus a carriage return. That program does not exist.

**Fix:** remove the carriage returns (`sed -i 's/\r$//' api/start.sh`) and rebuild.

## Investigation

### 1. See it fail

```console
$ curl http://127.0.0.1:8103/
curl: (7) Failed to connect to 127.0.0.1 port 8103 after 0 ms: Could not connect to server

$ docker compose ps -a --format 'table {{.Service}}\t{{.Status}}'
SERVICE   STATUS
api       Restarting (255) 1 second ago

$ docker compose logs --tail 3
api-1  | exec /app/start.sh: no such file or directory
api-1  | exec /app/start.sh: no such file or directory
api-1  | exec /app/start.sh: no such file or directory
```

The container starts, fails at once, and Docker starts it again, forever.

### 2. Is the file really there?

The container never stays up long enough to look inside, so I start a
throwaway one from the same image with a different command:

```console
$ docker compose run --rm --no-deps --entrypoint ls api -l /app/start.sh /bin/sh
-rwxrwxr-x 1 root root 182 Jan  1 17:33 /app/start.sh
lrwxrwxrwx 1 root root   4 Feb  4  2025 /bin/sh -> dash
```

It is there, and it is executable. Running it by hand gives the same odd answer:

```console
$ docker compose run --rm --no-deps --entrypoint sh api -c '/app/start.sh; echo "exit code $?"'
sh: 1: /app/start.sh: not found
exit code 127
```

### 3. What exactly is not found?

When the kernel runs a script, it reads the first line, `#!/bin/sh`, and
starts that program with the script as its argument. If the program in the
first line does not exist, the kernel says "no such file or directory", and
the message gets attached to the script's name. So the file that is missing
may be the interpreter.

`/bin/sh` exists, as step 2 showed. Unless the first line does not say `/bin/sh`:

```console
$ head -n 1 api/start.sh | od -c
0000000   #   !   /   b   i   n   /   s   h  \r  \n
0000013
```

There is a `\r` before the line end. The kernel looks for a program whose
name is `/bin/sh` followed by a carriage return. The whole file is like that:

```console
$ cat -A api/start.sh | head -n 4
#!/bin/sh^M$
# Starts the quote API.^M$
# GREETING is the welcome text the API puts in every answer.^M$
GREETING="Welcome to the quote API"^M$

$ file api/start.sh
api/start.sh: POSIX shell script, ASCII text executable, with CRLF line terminators
```

Windows ends a line with two characters, carriage return and line feed (CRLF).
Linux uses the line feed alone. The client's editor saved the file the
Windows way.

## Fix

```console
$ sed -i 's/\r$//' api/start.sh
$ docker compose up -d --build

$ ./check.sh
  PASS  the API answers with HTTP 200
  PASS  the greeting from start.sh is in the answer
Fixed.
```

That `sed` line is for GNU sed, the one on Linux. `dos2unix api/start.sh` does
the same where it is installed, and `tr -d '\r'` works everywhere: it is what
`solution.sh` uses.

## Keeping it from happening again

- **Stop uploading files by hand.** The client edited the file on a laptop and
  copied it to the server, so nothing stood between the editor and production.
  Build the image from the repository, and the next two points can do their work.
- **Let Git fix line endings for everyone.** A `.gitattributes` file with
  `*.sh text eol=lf` makes Git check shell scripts out with Linux line endings
  on every machine, Windows included. This repository has that rule for all
  text files, with one exception: this lab's `start.sh`.
- **Fail early.** A step in the build pipeline that stops when a script has
  carriage returns:

  ```bash
  if grep -rIl $'\r' --include='*.sh' .; then
      echo "Windows line endings in the scripts above" >&2
      exit 1
  fi
  ```

  The shorter `! grep ...` is a trap. A pipeline step usually runs under
  `bash -e`, and `bash -e` ignores the result of a command that starts with
  `!`. I tried it: the step went on with the file still there. That form only
  works as the very last line of a step.
- **Set the editor to LF.** In VS Code it is the `CRLF` / `LF` switch in the
  status bar. An `.editorconfig` file with `end_of_line = lf` sets it for the
  whole project in every editor that reads that file. VS Code needs the
  EditorConfig extension for it.

## How the lab stages this

`api/start.sh` is committed with CRLF line endings on purpose. The repository's
`.gitattributes` marks that one file as `-text`, so Git never converts it.
