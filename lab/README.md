# Lab

A container with Pike 8.0.1116, MariaDB and Roxen 6.3. `verify.sh` in the directory above needs
no container; this one is for what only a running server shows.

```bash
docker build -t pike-roxen-lab .
docker run --rm -it pike-roxen-lab
```

The image fails to build when Pike lacks a module that Roxen needs, because that is easier to see
than a server that stops.

What this container taught is in
[running-roxen.md](../skills/roxen-modules/references/running-roxen.md), marked **Lab** where the
source alone does not show it. The base is Ubuntu 22.04 because Pike 8.0.1116 did not build `Gz`
with the zlib 1.3 of 24.04:

```
zlib 1.2.11 -> checking working libz... yes
zlib 1.3    -> checking working libz... no
```

## Run it

```bash
docker run --rm pike-roxen-lab /lab/provision.sh     # Roxen answering HTTP
docker run --rm pike-roxen-lab /lab/load-module.sh   # + a real module loaded
```

`load-module.sh` installs [`TestLab.pike`](TestLab.pike) — a
`MODULE_LOCATION | MODULE_TAG` module — enables it by adding one line to the
configuration's `EnabledModules` region, restarts, and fetches `/labtest/probe`:

```
HTTP/1.1 200 OK
Server: Roxen/6.3.1779-git

LABTEST OK
encoded=([ /* 2 elements */  &#34;a&#34;: 1, &#34;b&#34;: ({ 2, 3 }) ])
not_query=/labtest/probe
misc_is_mapping=1
```

`&#34;` is `Roxen.html_encode_string` encoding the quotes that `sprintf("%O", …)` made. So
`Roxen.*`, `id->not_query`, `id->misc` and `Roxen.http_string_answer` all worked in the server.

The script asserts on that content rather than on the status code. Checking only the
status is how an earlier version of this lab reported a 404 page as a working admin
interface.
