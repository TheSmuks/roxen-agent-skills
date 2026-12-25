// Loads the modules printed in SKILL.md and claims.pike, and checks what the text says about them.
// Arguments: the directory with the modules from SKILL.md, then claims.pike.
// verify.sh counts the lines that start with "  check(", so keep one check to a line.
class Request {
  inherit TEST_ANY;
  mapping misc = ([ "defines": ([]) ]), eval_status = ([]), cache_status = ([]);
  mapping variables = ([ "who": "<i>" ]);
  object conf = TEST_CONF;
  multiset prestate = (<>);
  string not_query = "/x", method = "GET";
  int max_age = 300;
  void set_max_cache(int s) { max_age = s; }
  void lower_max_cache(int s) { max_age = min(max_age, s); }
}

object load(string file) { return compile_file(file)(TEST_CONF); }
object source(string code) { return compile_string("inherit \"module\";\n#include <module.h>\n" + code)(TEST_CONF); }

string page(object module, string rxml) {
  object parser = module->query_tag_set()(RXML.t_html(RXML.PXml), Request());
  parser->context->add_scope("form", ([ "name": "<i>" ]));
  parser->write_end(rxml);
  return parser->eval();
}

// The message of the error that f throws, or 0.
string fails(function f, mixed ... args) {
  mixed error = catch { f(@args); };
  return error && describe_error(error);
}

void check(string label, function|mixed test) {
  mixed result, error = catch { result = functionp(test) ? test() : test; };
  write("%s\t%s%s\n", result ? "ok" : "FAIL", label, error ? "\t" + (describe_error(error) / "\n")[0] : "");
}

int run(array(string) args) {
  object id = Request();
  object pages = load(args[0] + "/pages.pike"), tags = load(args[0] + "/tags.pike");
  object counter = load(args[0] + "/counter.pike"), filter = load(args[0] + "/filter.pike");
  object claims = load(args[1]);
  tags->start(0, TEST_CONF);
  object css = class { inherit Stdio.FakeFile; }("a");

  check("pages.pike: type, and several copies allowed", pages->register_module()[0] == 2 && !pages->register_module()[4]);
  check("a module is unique by default", tags->register_module()[4] == 1);
  check("the inherited query_location() returns the setting \"location\"", pages->query_location() == "/example/");
  check("pages.pike: \"\" is a directory", pages->find_file("", id) == -1);
  check("pages.pike: NOCACHE() works in find_file()", pages->find_file("load", id)->type == "text/plain" && id->max_age == 0);
  check("pages.pike: who is encoded, text/html is the default type", pages->find_file("who", id)->data == "<p>&lt;i&gt;</p>" && pages->find_file("who", id)->type == "text/html");
  check("pages.pike: other paths give 0", pages->find_file("x", id) == 0);
  check("pages.pike: find_dir() and stat_file() agree", equal(sort(pages->find_dir("", id)), ({ "load", "who" })) && pages->stat_file("load", id) && pages->stat_file("", id)[1] == -2 && !pages->stat_file("x", id) && sizeof(pages->find_dir_stat("", id)) == 2);
  check("Stdio.File() throws for a missing file, open() returns 0", fails(Stdio.File, "/nonexistent/x", "r") && !open("/nonexistent/x", "r"));

  check("tags.pike: arguments, encoding and a tag in the body", page(tags, "<repeat-line label='&form.name;' times='2'>a</repeat-line>") == "<b>&lt;i&gt;</b> a" * 2 && page(tags, "<repeat-line label='a'><repeat-line label='b'>c</repeat-line></repeat-line>") == "<b>a</b> <b>b</b> c");
  check("tags.pike: a missing required argument is an error", has_value(fails(page, tags, "<repeat-line>a</repeat-line>") || "", "Required argument"));
  check("tags.pike: prepare_context adds a scope", page(tags, "&example.unit;") == "pcs");
  check("add_scope() takes an RXML.Scope object", lambda() { object o = source("constant module_type = MODULE_TAG; class S { inherit RXML.Scope; mixed `[](string n, void|RXML.Context c, void|string s, void|RXML.Type t) { return n * 2; } } void start() { query_tag_set()->prepare_context = lambda(RXML.Context c) { c->add_scope(\"twice\", S()); }; }"); o->start(); return page(o, "&twice.ab;") == "abab"; });
  check("entities are encoded unless they end in :none", page(tags, "&form.name;&form.name:none;") == "&lt;i&gt;<i>");
  check("a class not named Tag* is skipped", claims->query_tag_set()->get_tag_names()->xml && !claims->query_tag_set()->get_tag_names()->late);
  check("the default content_type evaluates the body", page(claims, "<default><default>x</default></default>") == "[[x]]");
  check("content_type with RXML.PXml evaluates the body", page(claims, "<parsed><default>x</default></parsed>") == "[[x]]");
  check("RXML.t_xml and RXML.t_same alone leave the body unevaluated", page(claims, "<xml><default>x</default></xml>") == "[<default>x</default>]" && page(claims, "<same><default>x</default></same>") == "[<default>x</default>]");
  check("result_type on a Tag is ignored", page(claims, "<ignored>x</ignored>") == "[x]");
  check("a page refuses a tag that gives only RXML.t_text", has_value(fails(page, claims, "<refused>x</refused>") || "", "text/html is expected"));
  check("arguments are strings by default", page(claims, "<join a='1' b='2'/>") == "12");
  check("result goes into the page as it is, without evaluation", page(claims, "<raw a='&form.name;'/>") == "<default>x</default><i>");
  check("a returned array is evaluated when result_types has a parser", page(claims, "<built/>") == "[x]" && page(claims, "<unbuilt/>") == "<default>x</default>");

  check("counter.pike: query_provides(), and the setting is saved", counter->query_provides() == "example-counter" && counter->next("x") == "x 1" && counter->next("x") == "x 2" && sizeof(TEST_CONF->saved) == 2);
  check("a choice is TYPE_STRING_LIST or TYPE_INT_LIST with a sixth argument", has_prefix(sprintf("%O", claims->getvar("one")), "Variable.StringChoice") && has_prefix(sprintf("%O", claims->getvar("number")), "Variable.IntChoice") && has_prefix(sprintf("%O", counter->getvar("style")), "Variable.StringChoice"));
  check("without the sixth argument it is a list; TYPE_STRING ignores it", has_prefix(sprintf("%O", claims->getvar("list")), "Variable.StringList") && has_prefix(sprintf("%O", claims->getvar("ignored")), "Variable.String("));
  check("every setting type in the list works", lambda() { source("constant module_type = MODULE_ZERO; void create() { foreach (({ ({ 1, TYPE_INT, TYPE_FLAG }), ({ 1.0, TYPE_FLOAT }), ({ \"/a/\", TYPE_STRING, TYPE_TEXT, TYPE_PASSWORD, TYPE_LOCATION, TYPE_URL, TYPE_FILE, TYPE_DIR, TYPE_FONT }), ({ ({}), TYPE_STRING_LIST, TYPE_INT_LIST, TYPE_FILE_LIST, TYPE_DIR_LIST, TYPE_URL_LIST }) }), array a) foreach (a[1..], int type) defvar(\"v\" + type, a[0], \"\", type, \"\"); }"); return 1; });
  check("TYPE_MODULE and TYPE_CUSTOM throw", fails(source, "constant module_type = MODULE_ZERO; void create() { defvar(\"v\", 0, \"\", TYPE_MODULE, \"\"); }") && fails(source, "constant module_type = MODULE_ZERO; void create() { defvar(\"v\", 0, \"\", TYPE_CUSTOM, \"\"); }"));
  check("set() changes only the value in memory", lambda() { int n = sizeof(TEST_CONF->saved); counter->set("used", 9); return counter->query("used") == 9 && sizeof(TEST_CONF->saved) == n; });
  check("query() of an undeclared name throws", fails(counter->query, "nosuch"));

  check("filter.pike: leaves 0, -1, other types and no type alone", !filter->filter(0, id) && !filter->filter(-1, id) && !filter->filter(([ "data": "a", "type": "text/html" ]), id) && !filter->filter(([ "error": 404 ]), id));
  check("filter.pike: changes data, with a charset in the type", has_prefix(filter->filter(([ "data": "a", "type": "text/css; charset=utf-8" ]), id)->data, "a\n/*"));
  check("filter.pike: reads a file", lambda() { mapping r = filter->filter(([ "file": css, "type": "text/css" ]), id); return has_prefix(r->data, "a\n/*") && !r->file; });
  check("a module's filter() hides Pike's; predef::filter() reaches it", lambda() { string f = "constant module_type = MODULE_FILTER; mapping filter(mapping|int r, RequestID id) { return 0; } array odd(array(int) a) { return "; return fails(source, f + "filter(a, lambda(int i) { return i & 1; }); }") && equal(source(f + "predef::filter(a, lambda(int i) { return i & 1; }); }")->odd(({ 1, 2, 3 })), ({ 1, 3 })); });
  return 0;
}
