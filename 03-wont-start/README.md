# 03 · "No such file or directory", but the file is right there

**Area:** containers that do not start · **Level:** ★☆☆

## The ticket

> I only changed the welcome text in `start.sh`. I edited the file on my
> Windows laptop, uploaded it and rebuilt the container, like our developer
> showed me. Now the API does not come up at all. The log says the file does
> not exist. It does exist, I can see it!

## Start

```bash
docker compose up -d --build
./check.sh
```

The check fails now. You are done when it prints `Fixed.`

The API should answer on http://127.0.0.1:8103:

```bash
curl -i http://127.0.0.1:8103/
```

## Good to know

- The image is built from the `api` folder. After changing a file there, run
  `docker compose up -d --build` again.

## Hints

<details>
<summary>Hint 1</summary>

`docker compose ps -a` and `docker compose logs api` show what the container does.
</details>

<details>
<summary>Hint 2</summary>

The error names the script. But a script is run by the program named in its
first line. Is *that* program found?
</details>

<details>
<summary>Hint 3</summary>

Look at the first line byte by byte: `head -n 1 api/start.sh | od -c`
</details>

## Solution

[SOLUTION.md](SOLUTION.md) walks through the investigation. `./solution.sh` applies the fix.

## Clean up

```bash
docker compose down -v
git checkout -- .      # if you edited files in this folder
```
