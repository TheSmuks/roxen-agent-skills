# Running Roxen

Holds in Roxen 8.3.806, 6.3 and 6.1 unless a line names a version. **Lab** marks what was seen
once in the container in the repository's `lab/` (Roxen 6.3, Pike 8.0.1116, MariaDB 10.6.23) and
cannot be checked in the source. Run the commands in `server/`.

## Start and stop

- `./start` starts the server. `--config-dir=DIR` changes the configuration directory, which is
  `configurations/` beside `server/` by default.
- "Failed to open any port" with exit code 50 means that no configured port could be opened. A
  new server has none (**Lab**). Create the administration server first:
  `./start --program bin/create_configif.pike`. It asks for a name, a port URL, a user, the
  password twice, and a confirmation.
- The debug log is in `logs/debug/`, beside `server/`. Look there first: a database failure does
  not show in the browser (**Lab**).

## What Pike must have

The server prints which feature is missing and exits with code 0 when Pike is older than 8.0 or
lacks `Mysql.mysql` or `Regexp.PCRE`. 8.3 and 6.3 do the same for `Crypto.SHA256`,
`Crypto.AES.GCM` and `Crypto.ECC.Curve`. `Gz` has no such check: without it `Roxen.pmod` does
not compile, and many errors follow.

```bash
for m in Mysql.mysql Regexp.PCRE Gz Crypto.SHA256 Crypto.AES.GCM Crypto.ECC.Curve; do
  pike -e "write(\"$m: %s\\n\", undefinedp(master()->resolv(\"$m\")) ? \"MISSING\" : \"ok\");"
done
```

- The Pike 8.0 packages of Debian and Ubuntu have no `Regexp.PCRE`. Build Pike with
  `libpcre3-dev`, `default-libmysqlclient-dev`, `nettle-dev`, `libgmp-dev` and `zlib1g-dev`
  installed.
- Pike 8.0.1116 builds no `Gz` on zlib 1.3 (**Lab**). Pike 8.0.1956 does.

## Roxen on the system's MariaDB

Write `mysql-location.txt` in `server/`. These are all the keys it reads:

```
basedir = /usr
mysqld = /usr/sbin/mariadbd
mysqldump = /usr/bin/mariadb-dump
myisamchk = /usr/bin/myisamchk
mysqladmin = /usr/bin/mariadb-admin
mysql_upgrade = /usr/bin/mariadb-upgrade
```

The start accepts MariaDB 5.5, 10.0, 10.1 and 10.3, and in 8.3 also 10.6. Other 10.x and 11.x
versions need `./start -DALLOW_UNSUPPORTED_MYSQL`. MariaDB 10.2 is always refused.

Roxen 6.1 and 6.3 need two repairs that 8.3 has built in:

- **MariaDB 10.6 and newer: `offset` is a reserved word**, and `DBManager.pmod` creates a column
  of that name without quotes. The start then fails on a missing `roxen.dbs` (**Lab**). Quote it:
  ``sed -i 's/"offset INT UNSIGNED/"`offset` INT UNSIGNED/' etc/modules/DBManager.pmod``
- **MariaDB 10.4 and newer: `mysql.user` is a view.** `DBManager.pmod` writes to it to create its
  own users, and that fails. Every page is then a 404 with unevaluated RXML (**Lab**). Create the
  users before you start Roxen:

```sql
CREATE USER IF NOT EXISTS 'rw'@'localhost';
CREATE USER IF NOT EXISTS 'ro'@'localhost';
GRANT ALL PRIVILEGES ON *.* TO 'rw'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON *.* TO 'ro'@'localhost';
```

The data directory that Roxen 6.3 creates has system tables too old for MariaDB 10.6, and
`mariadb-upgrade` did not repair them (**Lab**). Create a new one with `mariadb-install-db` and
Roxen's own `my.cfg`, then the databases `roxen` and `local` and the users above.
`lab/provision.sh` in the repository does all of it.

## Add a module without the interface

Stop the server first: a running server rewrites this file. In `configurations/<server>`, add a
line to the region of the enabled modules. The name is the module's file name without `.pike`,
and `#0` is its first copy:

```xml
<region name='EnabledModules'>
  <var name='mymodule#0'> <int>1</int> </var>
```

## Scripts and checks outside the server

`./start --program script.pike` runs a script with Roxen's Pike and its module and include
paths, instead of the server's loader. The loader defines names that `Roxen.pmod` needs, so
`Roxen.pmod` does not compile there. Test a module in a running server.
