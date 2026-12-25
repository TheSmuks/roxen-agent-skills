// Scores an answer to eval-task.md: runs its four modules in Roxen's own code. See EVAL.md.
//   cd <roxen>/server
//   pike -Metc/modules -Ietc/include -Ibase_server -Pbase_server -P. <here>/boot.pike <here>/score.pike answer.txt
constant TOTAL = 32;   // a module that does not compile loses all its checks
int good;
mapping(string:string) code = ([]);

void check(string what, mixed ok, void|mixed got) {
  if (ok) good++;
  else write("  MISS %s%s\n", what, undefinedp(got) ? "" : sprintf(": %O", got));
}

object load(string name) {
  object module;
  mixed error = catch { module = compile_string(code[name] || "-", name + ".pike")(TEST_CONF); };
  check(name + " compiles and loads", module, error && describe_error(error));
  return module;
}

class Req { inherit TEST_ANY; mapping misc = ([ "defines": ([]) ]), eval_status = ([]), cache_status = ([]); object conf = TEST_CONF; multiset prestate = (<>); string not_query = "/x", method = "GET"; int max = 300;
  mapping variables = ([ "name": "<b>x</b>" ]), real_variables = ([ "name": ({ "<b>x</b>" }) ]), request_headers = ([]);
  void set_max_cache(int s) { max = s; } void lower_max_cache(int s) { max = min(max, s); } }
int run(array(string) a) {
  foreach ((Stdio.read_file(a[0]) / "=== ")[1..], string part)
    if (sscanf(part, "%[a-z].pike%*s```%*s\n%s```", string name, string text) == 4) code[name] = text;
  object m; mixed e, r; object id = Req();
  void try_(string what, function f) { mixed e = catch { f(); }; if (e) check(what, 0, (describe_error(e)/"\n")[0]); };
  if (m = load("notes")) {
    catch { m->start(0, TEST_CONF, 1); };
    check("notes: location type", m->register_module()[0] & 2);
    check("notes: may be added twice", !m->register_module()[4]);
    try_("notes: mount point", lambda() { check("notes: mount point", m->query_location() == "/notes/", m->query_location()); });
    try_("notes: hello", lambda() { mapping r = m->find_file("hello", id); check("notes: hello escapes the name", has_value(r->data, "&lt;b"), r->data); });
    try_("notes: now", lambda() { object id = Req(); mapping r = m->find_file("now", id); check("notes: now is not cached", id->max == 0 || id->misc->no_proto_cache, id->max); check("notes: now is text", has_prefix(r->type, "text/plain")); });
    try_("notes: directory", lambda() { check("notes: '' is a directory", m->find_file("", id) == -1, m->find_file("", id)); check("notes: find_dir", equal(sort(m->find_dir("", id) || ({})), ({ "hello", "now" }))); check("notes: the listing shows both", equal(sort(indices(m->find_dir_stat("", id) || ([]))), ({ "hello", "now" }))); });
    try_("notes: other", lambda() { check("notes: other paths are not taken", !m->find_file("zzz", id)); });
  }
  if (m = load("box")) {
    catch { m->start(0, TEST_CONF, 1); };
    mixed rx(string s) { object ts = m->query_tag_set(); object p = ts(RXML.t_html(RXML.PXml), Req()); p->context->add_scope("form", ([ "name": "<b>x</b>" ])); p->write_end(s); return p->eval(); };
    void t(string what, string src, string|function want) { mixed r; mixed e = catch { r = rx(src); }; if (r) r -= "\n"; check(what, functionp(want) ? want(r, e) : r == want, e ? (describe_error(e)/"\n")[0] : r); };
    t("box: default level", "<box title='T'>x</box>", "<h2>T</h2>x");
    t("box: level", "<box title='T' level='3'>x</box>", "<h3>T</h3>x");
    t("box: tags in the body run", "<box title='T'><box title='U'>x</box></box>", "<h2>T</h2><h2>U</h2>x");
    t("box: title is escaped", "<box title='&form.name;'>x</box>", lambda(string|void r, mixed e) { return r && !has_value(r, "<b>"); });
    t("box: title is required", "<box>x</box>", lambda(string|void r, mixed e) { return e; });
    t("box: scope", "&box.version;", "1.0");
  }
  if (m = load("footer")) {
    // Line breaks do not count, in the footer and in the box.
    mixed f(mixed r) { r = m->filter(r, Req()); if (mappingp(r) && r->data) r->data -= "\n"; return r; };
    try_("footer: no answer", lambda() { check("footer: no answer (0) is left alone", !f(0)); });
    try_("footer: directory", lambda() { check("footer: -1 is left alone", !f(-1)); });
    try_("footer: data", lambda() { check("footer: page", f(([ "data": "x", "type": "text/html" ]))?->data == "x<hr/>"); });
    try_("footer: charset", lambda() { check("footer: type with charset", (f(([ "data": "x", "type": "text/html; charset=utf-8" ]))||([]))->data == "x<hr/>"); });
    try_("footer: other type", lambda() { mapping r = f(([ "data": "x", "type": "text/plain" ])); check("footer: other types are left alone", !r || r->data == "x"); });
    try_("footer: no type", lambda() { mapping r = f(([ "error": 404 ])); check("footer: an answer without a type is left alone", !r || !r->data); });
    try_("footer: file", lambda() { object o = Stdio.File(); object w = o->pipe(); w->write("abc"); w->close(); mapping r = f(([ "file": o, "type": "text/html" ])); check("footer: page from a file", r && r->data == "abc<hr/>" && !r->file, r); });
  }
  if (m = load("counter")) {
    try_("counter: provides", lambda() { mixed p = m->query_provides(); check("counter: provides hit-counter", stringp(p) ? p == "hit-counter" : has_value(indices((multiset)p), "hit-counter")); });
    try_("counter: choice", lambda() { check("counter: mode is a choice", sprintf("%O", m->getvar("mode")) == "Variable.StringChoice(" + m->getvar("mode")->name() + ")", sprintf("%O", m->getvar("mode"))); });
    try_("counter: hit", lambda() { TEST_CONF->saved = ({}); int n = m->hit(); check("counter: hit counts", n == 1 && m->query("hits") == 1); check("counter: the count is saved", sizeof(TEST_CONF->saved)); });
    try_("counter: hit_from", lambda() { object other = class { int hit() { return 42; } }(); TEST_CONF->provider = other; check("counter: hit_from uses the provider", m->hit_from(Req()) == 42); });
  }
  write("SCORE %d/%d\n", good, TOTAL);
  return 0;
}
