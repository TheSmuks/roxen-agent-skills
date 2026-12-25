#!/bin/sh
# Check what the skill says against Roxen's source, in every version the text names, and run
# the modules printed in SKILL.md with Roxen's own RXML and module code.
#
#   ./verify.sh                            fetch the three pinned commits and check them
#   ROXEN_SRC=/path/to/Roxen ./verify.sh   check your own tree instead
#   PIKE=/path/to/pike ./verify.sh         the Pike for the checks that run code; it needs Gz
#
# A check passes only when it holds in every tree. Exits 1 when a check fails.

set -u

PIN_83=6ed456696088559c1b5e3dfdd2743ea49d43f8f6   # 8.3.806; the counts are from this one
PIN_63=e0bf14795d8d6299e2b33783df9dce90b0f27d5f   # 6.3.1779
PIN_61=4f1d04f82b3ea95f680cddab552d4912990c9c2f   # 6.1.248

HERE=$(cd "$(dirname "$0")" && pwd)
SKILL=$HERE/skills/roxen-modules/SKILL.md
RUNNING=$HERE/skills/roxen-modules/references/running-roxen.md
PIKE=${PIKE:-pike}
PASS=0; FAIL=0; SKIP=0
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT

ok()   { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; [ -z "${2:-}" ] || printf '       %s\n' "$2"; }
skip() { SKIP=$((SKIP+1)); printf '  skip %s\n' "$1"; }

# ---------------------------------------------------------------------- the trees
fetch() { # fetch <version> <commit>
  mkdir -p "$TMP/$1" && cd "$TMP/$1" && git init -q . \
    && git fetch -q --depth 1 https://github.com/pikelang/Roxen.git "$2" \
    && git checkout -q FETCH_HEAD
}
if [ -n "${ROXEN_SRC:-}" ]; then
  [ -d "$ROXEN_SRC/server/modules" ] || { echo "not a Roxen checkout: $ROXEN_SRC"; exit 1; }
  ln -s "$(cd "$ROXEN_SRC" && pwd)" "$TMP/yours"
  VERSIONS=yours
  echo "Roxen: $ROXEN_SRC. Checks that belong to one version are skipped."
else
  VERSIONS="8.3 6.3 6.1"
  echo "Fetching pikelang/Roxen: 8.3.806, 6.3.1779 and 6.1.248 ..."
  (fetch 8.3 $PIN_83) & a=$!; (fetch 6.3 $PIN_63) & b=$!; (fetch 6.1 $PIN_61) & c=$!
  wait $a && wait $b && wait $c || { echo "fetch failed"; exit 1; }
fi

# ------------------------------------------------------------------------ helpers
# flat <file> [function]: the file, or the function that starts at the first line matching the
# regular expression and ends at the next "}" in column 1, on one line with single spaces.
flat() {
  if [ -n "${2:-}" ]; then LC_ALL=C re=$2 awk '$0 ~ ENVIRON["re"] {p=1} p {print} p && /^}/ {exit}' "$1"
  else cat "$1"; fi 2>/dev/null | LC_ALL=C tr -s '[:space:]' ' '
}

ONLY=
# says <label> <file under server/> <function or ""> <extended regular expression>
says() { holds yes "$@"; }
says_not() { holds no "$@"; }
holds() {
  want=$1 label=$2 file=$3 func=$4 re=$5 wrong=
  if [ -n "$ONLY" ] && [ "$VERSIONS" = yours ]; then skip "$label"; return; fi
  for v in ${ONLY:-$VERSIONS}; do
    text=$(flat "$TMP/$v/server/$file" "$func")
    if [ -z "$text" ]; then wrong="$wrong $v (no such file or function)"; continue; fi
    if printf '%s' "$text" | LC_ALL=C grep -qE -- "$re"; then got=yes; else got=no; fi
    [ "$got" = "$want" ] || wrong="$wrong $v"
  done
  if [ -z "$wrong" ]; then ok "$label"; else bad "$label" "in $file, version:$wrong"; fi
}
# in_versions <versions> says ...: a statement about these versions only
in_versions() { ONLY=$1; shift; "$@"; ONLY=; }

CONF=base_server/configuration.pike
LOADER=base_server/roxenloader.pike
TYPES=etc/include/module_constants.h
HTTP=protocols/http.pike
ROXEN=etc/modules/Roxen.pmod
DBM=etc/modules/DBManager.pmod
GET='^(protected |private )?mapping.*low_get_file *\('

# --------------------------------------------------------------- recognise a module
echo; echo "recognise a module"
# count <number> <text>: module files with the text in 8.3; the number must stand in SKILL.md
count() {
  label="$1 module files have: $2"
  if [ "$VERSIONS" = yours ]; then skip "$label"; return; fi
  got=$(cd "$TMP/8.3/server" && find modules more_modules -name '*.pike' \
          -exec grep -lF -- "$2" {} + | wc -l | tr -d ' ')
  if [ "$got" != "$1" ]; then bad "$label" "found $got"
  elif ! grep -qw -- "$1" "$SKILL"; then bad "$label" "SKILL.md does not have this number"
  else ok "$label"; fi
}
count 170 ''
count 134 'constant module_type'
count 1 'inherit "module.pike"'
says 'inherit "module" is the usual form' modules/filesystems/filesystem.pike '' 'inherit "module";'

label="most source files are ISO-8859-1, a few UTF-8"; wrong=
for v in $VERSIONS; do
  latin=0; utf=0
  for f in $(cd "$TMP/$v/server" && LC_ALL=C grep -rl --include='*.pike' '[^ -~[:space:]]' modules more_modules); do
    if iconv -f utf-8 -t utf-8 "$TMP/$v/server/$f" >/dev/null 2>&1; then utf=$((utf+1)); else latin=$((latin+1)); fi
  done
  [ "$latin" -gt 85 ] && [ "$utf" -ge 1 ] && [ "$utf" -lt 20 ] || wrong="$wrong $v: $latin and $utf"
done
if [ -z "$wrong" ]; then ok "$label"; else bad "$label" "$wrong"; fi

# ------------------------------------------------------------- types and callbacks
echo; echo "types and callbacks"
bit() { says "MODULE_$1 is bit $2" $TYPES '' "constant MODULE_$1 = \(1<<$2\);"; }
bit EXTENSION 0;  bit LOCATION 1;  bit URL 2;        bit FILE_EXTENSION 3;  bit TAG 4
bit LAST 5;       bit FIRST 6;     bit AUTH 7;       bit TYPES 9;           bit DIRECTORIES 10
bit PROXY 11;     bit LOGGER 12;   bit FILTER 13;    bit PROVIDER 15;       bit USERDB 16
bit PROTOCOL 28;  bit CONFIG 29;   bit SECURITY 30;  bit EXPERIMENTAL 31
in_versions 8.3 bit DEPRECATED 27
in_versions '6.3 6.1' says_not "MODULE_DEPRECATED is only in 8.3" $TYPES '' 'MODULE_DEPRECATED'
says "MODULE_PARSER is MODULE_TAG" $TYPES '' 'constant MODULE_PARSER = MODULE_TAG;'

says "a callback is looked up by name, and a missing one is dropped" $CONF 'low_module_lookup\(int' \
  'return modules\[symbol\] - \(\{ 0 \}\);'
says "LOCATION: find_file() and query_location()" $CONF '^array location_modules\(' \
  'MODULE_LOCATION\).*me->find_file && me->query_location\(\)'
says "LOCATION: find_file(path after the mount point, id)" $CONF "$GET" \
  'fid=tmp\[1\]\( file\[ strlen\(loc\) \.\. \] \+ id->extra_extension, id\)'
says "TAG: query_tag_set() collects classes named Tag*" base_server/module.pike '^RXML.TagSet query_tag_set' \
  'glob \("Tag\*", indices \(this_object ?\(\)\)\)'
says "FILTER: filter(result, id); a mapping replaces the answer" $CONF '^mapping\|int get_file' \
  'if\(res2=tmp\(res,id\)\).*res=res2;'
says "FILTER is looked up as \"filter\"" $CONF '' 'low_module_lookup\(MODULE_FILTER, "filter"\)'
says "FIRST: first_try(id)" $CONF '' \
  'low_module_lookup\(MODULE_FIRST, "first_try"\).*first_modules\(\), function funp\)[^=]*FILE = funp\( id \)'
says "LAST: last_resort(id); 1 starts again" $CONF '' \
  'low_module_lookup\(MODULE_LAST, "last_resort"\).*if\(ret = funp\(id\)\) \{ \\ if \(ret == 1\) \{ [^}]*return RECURSE_CALL;'
says "URL: remap_url(id, file)" $CONF '' 'low_module_lookup\(MODULE_URL, "remap_url"\)'
says "URL: a mapping is the answer, an object continues" $CONF "$GET" \
  'tmp=funp\( id, file \);.*if\(mappingp\(tmp\)\) \{[^}]*return tmp; \} if\(objectp\( tmp \)\) \{[^;]*;[^;]*;[^;]*low_get_file\( tmp, no_magic \)'
says "FILE_EXTENSION: query_file_extensions()" $CONF '' \
  'low_module_lookup\(MODULE_FILE_EXTENSION\).{0,200}me->query_file_extensions\(\)'
says "FILE_EXTENSION: handle_file_extension(file, ext, id)" $CONF "$GET" 'tmp=funp\(fid, loc, id\);'
says "DIRECTORIES: parse_directory(id)" $CONF '' 'fid = dir_module->parse_directory\(id\);'
says "TYPES: type_from_extension()" $CONF '' 'MODULE_TYPES\).{0,60}types_fun = me->type_from_extension;'
says "TYPES: gives type and encoding" modules/misc/contenttypes.pike '' \
  'type_from_extension\(string ext\) //! Return an array <tt>\(\{ content_type, content_encoding \}\)'
says "LOGGER: log(id, file); nonzero stops the rest" $CONF '^void log\(mapping file' \
  'if\( f\( request_id, file \) \) return; \} if\( !log_function \)'
says "PROVIDER: a string, an array or a multiset" $CONF '' \
  'provs = [a-z]+->query_provides\(\); if \(stringp\(provs\)\) \{ provs = \(< provs >\); \} else if \(arrayp\(provs\)\) \{ provs = mkmultiset\(provs\);'
says "USERDB: find_user(name)" modules/examples/userdb_ex.pike '' 'User find_user\( string s, RequestID id \)'
says "AUTH: authenticate(id, db)" $CONF '^User authenticate' 'method->authenticate\( id, database \)'
says "EXTENSION: only an error in the log" $CONF '' \
  'if\(module_type & MODULE_EXTENSION\) \{ report_error\("%s is an MODULE_EXTENSION, that type is no "[^}]*\}'
says "the bits from 27 or 28 up are flags for information" $TYPES '' \
  'Not _really_ types.*MODULE_PROTOCOL.*MODULE_CONFIG.*MODULE_SECURITY.*MODULE_EXPERIMENTAL'
says_not "no callback is looked up for the flags or PROXY" $CONF '' \
  'low_module_lookup\(MODULE_(PROXY|SECURITY|CONFIG|PROTOCOL|EXPERIMENTAL|DEPRECATED)'

# ------------------------------------------------------------- order of a request
echo; echo "the order of a request"
says "first_try, then get_file, then last_resort" $CONF '^mixed handle_request *\(' \
  'TRY_FIRST_MODULES.*if\(!mappingp\(file\) && !mappingp\(file = get_file\(id\)\)\) TRY_LAST_MODULES'
says "remap_url, find_file, parse_directory, handle_file_extension, content type" $CONF "$GET" \
  'url_modules\(\).*location_modules\(\).*if\(fid == -1\).*parse_directory\(id\).*if\(objectp\(fid\) && \(tmp = file_extension_modules.*if\(objectp\(fid\)\).*type_from_filename'
says "locations: _priority first, then the longer mount point" $CONF '^array location_modules\(' \
  'me->query\("_priority"\); if \(pri != prev_pri\) \{ // Order after longest prefix length sort\(map\(level_locations, lambda\(string loc\) \{ return -sizeof\(loc\);'
says "a higher priority comes first" $CONF '^private array\(function\|RoxenModule\) low_module_lookup' \
  'reverse\(filter\(sorted_modules,'
says "modules are sorted by priority" $CONF '' \
  'sorted_module_types = map\(sorted_modules, module_sort_key\); sort\(sorted_module_types, sorted_modules\);'
says "a mapping from find_file is returned before any RXML evaluation" $CONF "$GET" \
  'tmp\[1\]\( file\[ strlen\(loc\).*if\(mappingp\(fid\)\) \{[^}]*return fid; \}.*parse_directory'
says "rxmlparse.pike evaluates html, htm and rxml files" modules/tags/rxmlparse.pike '' \
  'If this module is not added to a configuration, // no RXML parsing.*defvar\("toparse", \(\{ "html", "htm", "rxml" \}\)'
says_not "filter() does not run on answers of first_try and last_resort" $CONF '^mixed handle_request *\(' \
  'filter_module'
says "no answer is a 404" $CONF '' '"<return code=.404. />" \+ query\("ZNoSuchFile"\)'
says "\"Resolve path...\" is in the administration interface" config_interface/actions/resolv.pike '' \
  '"Resolve path\.\.\."'

# --------------------------------------------------------------- location modules
echo; echo "location modules"
says "calls are serialised unless thread_safe is set" $CONF '' \
  'else if \(f->thread_safe\) \{ .{0,80}thread_safe\[f\]\+\+;'
says "GET answers may stay in the RAM cache" $HTTP '' \
  'if\( method == "GET" \|\| method == "HEAD" \) \{ // NOTE: Setting misc->cacheable enables use of the RAM_CACHE. misc->cacheable = INITIAL_CACHEABLE;'
says "for 300 seconds" etc/include/config.h '' '# ?define INITIAL_CACHEABLE 300 '
says "start turns the RAM cache on" start '' 'DEFINES="\$DEFINES -DRAM_CACHE '
says "CACHE() lowers the limit of \`id\`" etc/include/roxen.h '' \
  '#define REQUESTID id .*#define CACHE\(seconds\) REQUESTID->lower_max_cache \(seconds\)'
says "NOCACHE() sets it to 0" etc/include/roxen.h '' '#define NOCACHE\(\) REQUESTID->set_max_cache \(0\)'
says "http_string_answer(text, type)" $ROXEN '' 'http_string_answer\(string text, string\|void type\)'
says "http_low_answer(status, html)" $ROXEN '' 'http_low_answer\( int status_code, string data \)'
says "http_status(status, message)" $ROXEN '' 'http_status \(int status_code, void\|string message'
says "http_redirect(url, id)" $ROXEN '' 'http_redirect\( string url, RequestID\|void id'
says "http_rxml_answer(rxml, id) evaluates" $ROXEN '^mapping.*http_rxml_answer' \
  'id->conf->parse_rxml\) \(rxml, id, file\);'
says "stat_file(): mode, size, atime, mtime, ctime, uid, gid; -2 is a directory" modules/examples/location.pike '' \
  '\(\{ mode, size, atime, mtime, ctime, uid, gid \}\).*Minus two //! means that it is a directory'

says "a listing uses find_dir_stat()" modules/tags/diremit.pike '' 'id->conf->find_dir_stat\( d, id \)'
says "a listing leaves out names without a stat_file()" base_server/module.pike '^mapping\(string:Stat\) find_dir_stat' \
  'st = stat_file\(replace\(f \+ "/" \+ fname, "//", "/"\), id\); if \(st\) \{ res\[fname\] = st;'

# --------------------------------------------------- RXML, settings and the request
echo; echo "RXML, settings and the request"
says "Roxen.parse_rxml() is not for use inside a tag" $ROXEN '^string parse_rxml\(' \
  'Try to avoid using this function to parse recursively;.*p-code //! compilation, streaming operation and continuations, won.t work'
says "prepare_context runs for each new context" etc/modules/RXML.pmod/module.pmod '' \
  'Context ctx = Context \(this_object\(\), id\); call_prepare_funs \(ctx\);.*if \(prepare_context\) funs \+= \(\{prepare_context\}\);'
says "stored settings are set after create() and before start()" $CONF '' \
  'me->setvars\(stored_vars\);.{0,100}if\(!nostart\) call_start_callbacks\( me, moduleinfo, module \);'
says "start(0, conf) when the module is loaded" $CONF '^void call_high_start_callbacks' \
  '\(me, "start", 0, this, newly_added\)|me->start\( ?0, this_object\(\), newly_added'
says "save() stores and calls start(2, conf)" $CONF '^int save_one\(' \
  'store\(q, o->query\(\), 0, this_object\(\)\); invalidate_cache\(\);.*("start", 2, this|o->start\( ?2, this)'
says "save() is save_one() of the server" base_server/module.pike '' \
  'my_configuration\(\)->save_one\( this_object\(\) \);.{0,120}void save\(\) \{ save_me\(\); \}'
says "call_provider() gives the first nonzero result, else 0" $CONF '^mixed call_provider' \
  'foreach\(get_providers\(provides\), RoxenModule mod\) .*if \(ret = f\(@args\)\) \{ return ret; \} \} \} \} ?$'
says "get_provider() gives 0 without a provider" $CONF '^RoxenModule get_provider\(' \
  'if ?\(sizeof ?\(prov\)\) return prov\[0\]; return 0;'
says "id->variables joins repeated values with \\0" base_server/prototypes.pike '' \
  'separated with \\0 \(the null character\) in this mapping'
says "id->real_variables has arrays" base_server/prototypes.pike '' 'mapping \(string:array ?(\(string\) ?)?\) real_variables;'
says "id->misc hands data to other modules" base_server/prototypes.pike '' \
  'mapping misc; [^;]*your own request-local data for //! passing between modules'
says "id->not_query is the path below the server's URL" base_server/prototypes.pike '' \
  'string not_query; //! The path to the requested resource that is below the virtual //! server.s mountpoint'
for f in debug notice warning error; do
  says "report_$f() writes to the debug log" $LOADER "^void report_$f\\(" 'debug log'
  says "report_$f() takes a sprintf format" $LOADER '' "void report_$f\((LocaleString\|)?sprintf_format message"
done
says "module directories: local/modules/, then modules/" base_server/global_variables.pike '' \
  'defvar\("ModuleDirs", \(\{ "\$LOCALDIR/modules/", "modules/" \}\)'
says "local/ is beside server/" start '' ' LOCALDIR=\.\./local '
says "a running server writes the whole configuration file again" base_server/read_config.pike '^private void really_save_it' \
  'encode_regions\( data(\[0\])?, config \);.*(safe_save_config_file\(config_name, enc_data\)|fd->write\( data \))'
for f in location filter last userdb_ex common_api; do
  says "modules/examples/$f.pike is a module" modules/examples/$f.pike '' 'inherit "module"'
done

# ------------------------------------------------------------------- running Roxen
echo; echo "running Roxen"
says "configurations/ beside server/ is the default" start '' ' DIR=\.\./configurations '
says "--config-dir=DIR" start '' "DIR=.echo \\\$1 \| sed -e 's/--config-dir=//'"
says "exit code 50: no port could be opened" start '' '50\) dp "Failed to open any port\. Shutdown\.".*exit 50'
says "create_configif.pike asks in the order the text gives" bin/create_configif.pike '' \
  '"Server name:".*"Port URL:".*"Administrator user name:".*"Administrator password:".*"Administrator password \(again\):".*"Are the settings above correct'
says "the debug log is in logs/debug/" start '' 'Defaults to \.B\.\./logs/debug/B\.'
says "Pike older than 8.0 stops the start" $LOADER '' \
  '#if __VERSION__ < 8\.0 report_debug\([^;]*\); _exit\(0\)'
for m in Mysql.mysql Regexp.PCRE; do
  says "no $m: a message, then exit code 0" $LOADER '' \
    "#if !constant \($m\) report_debug \([^;]*\); _exit\(0\);"
done
for m in Crypto.SHA256 Crypto.AES.GCM Crypto.ECC.Curve; do
  in_versions '8.3 6.3' says "no $m in 8.3 and 6.3: a message, then exit code 0" $LOADER '' \
    "#if !constant \($m\) report_debug \([^;]*\); _exit\(0\);"
done
in_versions 6.1 says_not "6.1 has no check for Crypto" $LOADER '' '#if !constant ?\(Crypto'
says_not "no such check for Gz" $LOADER '' '#if !constant ?\(Gz[^)]*\) report_debug ?\([^;]*\); _exit'
says "Roxen.pmod uses Gz.File" $ROXEN '' 'Gz\.File'
says "mysql-location.txt has exactly the six keys" $LOADER '' \
  '\(< "basedir", "mysqld", "myisamchk", "mysqladmin", "mysqldump", "mysql_upgrade",? >\)|"mysql_upgrade", .{0,60}>\)'
says "10.x and 11.x need the define, 10.2 never works" $LOADER '' \
  'mariadb_maybe_versions = \(\{ "5\.\*", "10\.\*", "11\.\*" \}\);.*mariadb_bad_versions = \(\{ "10\.2\.\*" \}\);.*#ifdef ALLOW_UNSUPPORTED_MYSQL'
good='mariadb_good_versions = \(\{ "5\.5\.\*", "10\.0\.\*", "10\.1\.\*", "10\.3\.\*"'
in_versions 8.3 says "8.3 accepts MariaDB 5.5, 10.0, 10.1, 10.3 and 10.6" $LOADER '' "$good, \"10\.6\.\*\" \}\);"
in_versions '6.3 6.1' says "6.x accepts MariaDB 5.5, 10.0, 10.1 and 10.3" $LOADER '' "$good \}\);"
in_versions 8.3 says "8.3 quotes the column offset" $DBM '' '"`offset` INT UNSIGNED'
in_versions 8.3 says "8.3 creates its users with GRANT" $DBM 'void set_perms_in_user_table' 'CREATE USER IF NOT EXISTS.*GRANT ALL PRIVILEGES'
in_versions '6.3 6.1' says "6.x writes to mysql.user" $DBM 'void set_perms_in_user_table' 'REPLACE INTO user .*UPDATE user SET'
in_versions '6.3 6.1' says_not "6.x has no GRANT" $DBM '' 'GRANT ALL PRIVILEGES'

label="6.x: the printed sed command quotes offset"
sed_cmd=$(sed -n 's/.*``\(sed -i .*\)``.*/\1/p' "$RUNNING")
if [ "$VERSIONS" = yours ]; then skip "$label"
else
  wrong=
  for v in 6.3 6.1; do
    mkdir -p "$TMP/sed/$v/etc/modules" && cp "$TMP/$v/server/$DBM" "$TMP/sed/$v/etc/modules/"
    grep -q '"offset INT UNSIGNED' "$TMP/sed/$v/$DBM" || wrong="$wrong $v: already quoted"
    (cd "$TMP/sed/$v" && sh -c "${sed_cmd:-false}") && grep -q '"`offset` INT UNSIGNED' "$TMP/sed/$v/$DBM" \
      || wrong="$wrong $v: not quoted"
  done
  if [ -z "$wrong" ]; then ok "$label"; else bad "$label" "$wrong"; fi
fi
says "the EnabledModules region" bin/create_configif.pike '' \
  "<region name='EnabledModules'> <var name='config_filesystem#0'> <int>1</int> </var>"
says "config_filesystem#0 is a file name without .pike" modules/configuration/config_filesystem.pike '' 'inherit "module"'
says "#0 is a copy of the module" $CONF '' 'sscanf \(modname, "%s#%d", string base_modname, int mod_copy\)'
says "the default mount point has TYPE_LOCATION" modules/filesystems/filesystem.pike '' 'TYPE_LOCATION'
says "--program replaces the loader" start '' "program=\"?base_server/roxenloader\.pike\"?.*'--program'\) program=\"\\\$2\""

# ------------------------------------------------------------ run the printed modules
echo; echo "the modules printed in SKILL.md, in Roxen's own code (test/)"
RUN=$(grep -c '^  check(' "$HERE/test/skill.pike")
harness() { # harness <version> <script> <args...>
  v=$1; shift
  (cd "$TMP/$v/server" && "$PIKE" -Metc/modules -Ietc/include -Ibase_server -Pbase_server -P. "$@")
}
if ! "$PIKE" -e 'exit(!master()->resolv("Gz.File"));' >/dev/null 2>&1; then
  i=0; while [ $i -lt $((RUN+1)) ]; do SKIP=$((SKIP+1)); i=$((i+1)); done
  echo "  skip all $((RUN+1)): $PIKE is missing or has no Gz. Set PIKE to one that has."
else
  mkdir "$TMP/modules"
  awk -v dir="$TMP/modules" '
    /^```pike/ { inside = 1; next }
    /^```/     { inside = 0; file = ""; next }
    inside && !file && /^\/\/ [a-z]+\.pike$/ { file = dir "/" $2 }
    inside && file { print > file }' "$SKILL"
  echo 'int main() { master()->resolv("Roxen"); return 0; }' > "$TMP/plain.pike"
  for v in $VERSIONS; do
    harness $v "$HERE/test/boot.pike" "$HERE/test/skill.pike" "$TMP/modules" "$HERE/test/claims.pike" \
      > "$TMP/$v.out" 2> "$TMP/$v.err"
  done
  tab=$(printf '\t')
  sed -n 's/^  check("\(\([^"\\]\|\\.\)*\)".*/\1/p' "$HERE/test/skill.pike" | sed 's/\\"/"/g' > "$TMP/labels"
  while read -r label; do
    wrong=
    for v in $VERSIONS; do grep -qxF "ok$tab$label" "$TMP/$v.out" || wrong="$wrong $v"; done
    if [ -z "$wrong" ]; then ok "$label"
    else set -- $wrong; bad "$label" "version:$wrong $(grep -hF "$tab$label$tab" "$TMP/$1.out" | cut -f3; tail -1 "$TMP/$1.err")"; fi
  done < "$TMP/labels"
  wrong=
  for v in $VERSIONS; do
    harness $v "$TMP/plain.pike" 2>&1 | grep -q 'Roxen.pmod:[0-9]*:' || wrong="$wrong $v"
  done
  label="Roxen.pmod does not compile without the loader"
  if [ -z "$wrong" ]; then ok "$label"; else bad "$label" "version:$wrong"; fi
fi

# --------------------------------------------------------------------- this repository
echo; echo "this repository"
if command -v claude >/dev/null 2>&1; then
  for f in "$HERE" "$HERE/.claude-plugin/marketplace.json"; do
    out=$(claude plugin validate "$f" --strict 2>&1)
    case $out in *"Validation passed"*) ok "claude plugin validate: ${f##*/}" ;;
                 *) bad "claude plugin validate: ${f##*/}" "$(printf '%s' "$out" | tail -2)" ;; esac
  done
else
  skip "claude plugin validate: plugin (no claude command)"
  skip "claude plugin validate: marketplace (no claude command)"
fi

for s in "$HERE"/skills/*/; do
  s=$(basename "$s")
  if grep -q "\"./skills/$s\"" "$HERE/.claude-plugin/plugin.json"; then ok "plugin.json lists $s"; else bad "plugin.json lists $s"; fi
  if sed -n 2p "$HERE/skills/$s/SKILL.md" | grep -qx "name: $s"; then ok "$s: the name is the directory's"; else bad "$s: the name is the directory's"; fi
done

instructions=$(sed -n 's|.*run cp "$SRC/\.github/instructions/\([a-z]*\.instructions\.md\)".*|\1|p' "$HERE/install.sh" | head -1)
if [ -n "$instructions" ] && [ -f "$HERE/.github/instructions/$instructions" ]; then ok "install.sh copies an instructions file that exists"
else bad "install.sh copies an instructions file that exists" "it names: ${instructions:-none}"; fi
if sed 1,4d "$HERE/.github/instructions/roxen.instructions.md" | cmp -s - "$HERE/AGENTS.md"; then ok "AGENTS.md and the Copilot instructions are the same"
else bad "AGENTS.md and the Copilot instructions are the same"; fi

label="install.sh adds the rules once, also beside the Pike rules"
mkdir "$TMP/project" && echo '# Pike Working Rules' > "$TMP/project/AGENTS.md"
(cd "$TMP/project" && HOME=$TMP "$HERE/install.sh" codex && HOME=$TMP "$HERE/install.sh" codex) >/dev/null 2>&1
if [ "$(grep -c '^# Roxen Working Rules' "$TMP/project/AGENTS.md")" = 1 ]; then ok "$label"; else bad "$label"; fi

label="every link to a file in the repository works"; wrong=
for f in README.md INSTALL.md EVAL.md lab/README.md skills/*/SKILL.md skills/*/references/*.md; do
  for f in "$HERE"/$f; do
    for l in $(grep -oE '\]\([^)#: ]+[)#]' "$f" | sed 's/^..//; s/.$//'); do
      [ -e "$(dirname "$f")/$l" ] || wrong="$wrong ${f#"$HERE"/}: $l"
    done
  done
done
if [ -z "$wrong" ]; then ok "$label"; else bad "$label" "$wrong"; fi

# This check counts itself, and skipped ones count too, so the number is the same everywhere.
total=$((PASS+FAIL+SKIP+1))
if grep -q "checks-${total}_" "$HERE/README.md"; then ok "the README badge says $total checks"
else bad "the README badge says $total checks"; fi

echo; printf 'passed: %d   failed: %d   skipped: %d\n' "$PASS" "$FAIL" "$SKIP"
[ "$FAIL" -eq 0 ]
