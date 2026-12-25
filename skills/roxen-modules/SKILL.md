---
name: roxen-modules
description: >
  Read, write and debug Roxen WebServer modules in Pike: which callback the server calls for
  each module_type, find_file and response mappings, RXML tags and scopes (RXML.Tag,
  RXML.Frame), settings with defvar, RequestID, caching, and the order in which modules see a
  request. Also covers getting a Roxen server to start (Pike features, MariaDB). Use when a
  Pike file uses module_type, defvar, find_file, query_location or RXML, when an RXML tag or
  a module "does nothing", when tracing which module answers a URL, or when Roxen will not
  start. Triggers on: Roxen, RXML, RequestID, MODULE_LOCATION, MODULE_TAG, MODULE_FILTER.
---

# Roxen modules

Everything here holds in Roxen 8.3.806, 6.3 and 6.1 unless a line names a version.
Roxen's own annotated templates are in `server/modules/examples/`.

## Recognise a module

- Search for `constant module_type`: 134 of the 170 bundled module files have it. The usual
  inherit is `inherit "module";`. Only 1 file writes `inherit "module.pike"`.
- `module_type` is a bit field, such as `MODULE_LOCATION | MODULE_TAG`: read every bit.
- Most source files are ISO-8859-1 and a few are UTF-8. Run `file` on a file before you edit
  it, and write it back in the same encoding.

## Types and callbacks

The server finds a callback by its exact name. A misspelt one is never called, and nothing
is logged.

| `MODULE_` type | Function the server calls | Return value |
|---|---|---|
| `LOCATION` | `find_file(string path, RequestID id)`, `query_location()` | see below |
| `TAG` (= `PARSER`) | `query_tag_set()`, inherited: collects the `Tag*` classes | |
| `FILTER` | `filter(mapping\|int result, RequestID id)` | a mapping replaces the answer, 0 keeps it |
| `FIRST` | `first_try(RequestID id)` | a mapping is the answer, 0 continues |
| `LAST` | `last_resort(RequestID id)` | a mapping is the answer, 1 starts the request again |
| `URL` | `remap_url(RequestID id, string file)` | a mapping is the answer, `id` continues with the changed request |
| `FILE_EXTENSION` | `query_file_extensions()`, `handle_file_extension(Stdio.File file, string ext, RequestID id)` | a mapping, another file, or 0 |
| `DIRECTORIES` | `parse_directory(RequestID id)` | a mapping |
| `TYPES` | `type_from_extension(string ext)` | `({ type, encoding })` |
| `LOGGER` | `log(RequestID id, mapping file)` | nonzero stops later loggers and the normal log |
| `PROVIDER` | `query_provides()` | service name, or several in an array or multiset |
| `USERDB` | `find_user(string name)` | see `examples/userdb_ex.pike` |
| `AUTH` | `authenticate(RequestID id, UserDB db)` | a `User` or 0 |

`MODULE_EXTENSION` no longer works: the server only logs an error. No function is called for
`PROXY`, `SECURITY`, `CONFIG`, `PROTOCOL`, `EXPERIMENTAL` and `DEPRECATED` (8.3 only).

## The order of a request

1. `first_try()`, then `remap_url()`.
2. `find_file()` of each location module whose mount point starts the path: higher
   `_priority` first, then the longer mount point, until one returns nonzero.
3. If it returned -1 (a directory): `parse_directory()`.
4. If it returned a file object: `handle_file_extension()`, then the content type.
   RXML in `.html`, `.htm` and `.rxml` files is evaluated here, by `tags/rxmlparse.pike`.
   A server without that module sends the tags to the browser as they are.
5. `filter()`. It does not see answers from `first_try()` and `last_resort()`.
6. If there is still no mapping: `last_resort()`, then 404. Last of all, `log()`.

To find which module answers a URL, use "Resolve path..." in the administration interface:
it shows this order for one URL. In the files, mount points are settings, so search the
server's file in `configurations/`, then `TYPE_LOCATION` in the modules for the defaults.

## Location modules

```pike
// pages.pike
#include <module.h>
#include <roxen.h>
inherit "module";

constant module_type = MODULE_LOCATION;
constant module_name = "Example: pages";
constant module_unique = 0;  // allows several copies in one server; the default is 1
constant thread_safe = 1;    // without it the server makes one call at a time

mapping pages = ([ "load": "text/plain", "who": "text/html" ]);

void create() {
  // The inherited query_location() returns the setting "location".
  defvar("location", "/example/", "Mount point", TYPE_LOCATION, "Where the pages are.");
}

mixed find_file(string path, RequestID id) {   // path: what follows the mount point
  if (path == "") return -1;                   // a directory: find_dir() lists it
  if (path == "load") {
    NOCACHE();
    return Roxen.http_string_answer(sprintf("%d\n", gethrvtime()), "text/plain");
  }
  if (path == "who")
    return Roxen.http_string_answer(
      "<p>" + Roxen.html_encode_string(id->variables->who || "nobody") + "</p>");
  return 0;                                    // not mine: the next module is asked
}

array(string) find_dir(string path, RequestID id) {
  return path == "" && indices(pages);
}

// ({ mode, size, atime, mtime, ctime, uid, gid }); size -2 is a directory
array(int) stat_file(string path, RequestID id) {
  if (has_prefix(path, "/")) path = path[1..];   // a listing asks for "/load"
  if (path == "" || path == ".") return ({ 040755, -2, 0, 0, 0, 0, 0 });
  return pages[path] && ({ 0100644, 0, 0, 0, 0, 0, 0 });
}
```

- **The server caches GET answers in RAM for up to 300 seconds.** When the answer changes
  over time, call `NOCACHE()`, or `CACHE(seconds)` for a shorter limit. Both need
  `<roxen.h>` and a variable named `id`.
- A directory listing shows only names for which `stat_file()` returns a value, and it asks with
  a leading slash at the mount point. Without that, the listing is empty.
- `find_file()` returns a mapping, a `Stdio.File`, -1 or 0. A string is not served: the
  client gets a 404.
- Helpers: `Roxen.http_string_answer(text, type)`, `http_low_answer(status, html)`,
  `http_status(status, message)`, `http_redirect(url, id)`. RXML in a returned mapping is not
  evaluated; `http_rxml_answer(rxml, id)` evaluates it first.
- `Stdio.File(path, "r")` throws when the file is missing; `open(path, "r")` returns 0.

## RXML tags

```pike
// tags.pike
#include <module.h>
inherit "module";

constant module_type = MODULE_TAG;
constant module_name = "Example: tags";

class TagRepeat {                  // the class name must start with "Tag"
  inherit RXML.Tag;
  constant name = "repeat-line";   // <repeat-line label="..." times="2">...</repeat-line>
  mapping(string:RXML.Type) req_arg_types = ([ "label": RXML.t_text(RXML.PEnt) ]);
  mapping(string:RXML.Type) opt_arg_types = ([ "times": RXML.t_int(RXML.PEnt) ]);

  class Frame {
    inherit RXML.Frame;
    array do_return(RequestID id) {
      string line = "<b>" + Roxen.html_encode_string(args->label) + "</b> " + content;
      result = line * (args->times || 1);
      return 0;
    }
  }
}

void start(int when, Configuration conf) {
  query_tag_set()->prepare_context = lambda(RXML.Context c) {
    c->add_scope("example", ([ "unit": "pcs" ]));   // &example.unit;
  };
}
```

- **A class named `RepeatTag` is skipped without a message.** The inherited
  `query_tag_set()` collects `glob("Tag*", indices(this_object()))`.
- **The parser in `content_type` decides whether tags in the body are evaluated**, not the
  type. The default, `RXML.t_same(RXML.PXml)`, evaluates them, so declare nothing. Setting
  `RXML.t_xml` or `RXML.t_same` without `(RXML.PXml)` gives the body unevaluated.
- `result` goes into the page as it is: encode what comes from arguments or the request.
  Entities in the page, such as `&form.name;`, are encoded unless they end in `:none`.
- Arguments are strings unless a type is declared: `args->a + args->b` joins "1" and "2" to
  "12". A missing required argument is an RXML error.
- The output type is `result_types`, an array on the Tag. `result_type` on a Tag is ignored.
  Normally leave it out: a page refuses a tag that gives only `RXML.t_text`.
- A tag without a body: `constant flags = RXML.FLAG_EMPTY_ELEMENT;`.
- To output RXML that must be evaluated, `return ({ rxml });` from `do_return` and declare
  `array(RXML.Type) result_types = ({ RXML.t_any(RXML.PXml) });`. Without the parser it stays
  text. Do not call `Roxen.parse_rxml()` inside a tag: caching and streaming stop working.
- `prepare_context` runs for every page, so keep it cheap. For values computed on demand,
  give `add_scope` an object of a class that inherits `RXML.Scope`.

## Settings

```pike
// counter.pike
#include <module.h>
inherit "module";

constant module_type = MODULE_PROVIDER;
constant module_name = "Example: counter";

void create() {
  defvar("style", "plain", "Style", TYPE_STRING_LIST, "How to write it.",
         ({ "plain", "loud" }));
  defvar("used", 0, "Used", TYPE_INT, "Number of calls so far.");
}

string query_provides() { return "example-counter"; }

string next(string name) {
  set("used", query("used") + 1);
  save();
  return name + " " + query("used") + (query("style") == "loud" ? "!" : "");
}
```

- A choice of one value is `TYPE_STRING_LIST` or `TYPE_INT_LIST` with the values as the sixth
  argument. Without that argument the setting is a list. `TYPE_STRING` ignores it.
- Types: `TYPE_STRING`, `INT`, `FLOAT`, `FLAG`, `TEXT`, `PASSWORD`, `LOCATION`, `URL`, `FILE`,
  `DIR`, `FONT`, and the lists `STRING_LIST`, `INT_LIST`, `FILE_LIST`, `DIR_LIST`, `URL_LIST`.
  `TYPE_MODULE` and `TYPE_CUSTOM` are defined too, but `defvar()` throws an error for them.
- `create()` runs before the stored values are loaded, so `query()` gives only defaults
  there. Read settings where you use them, or in `start(int when, Configuration conf)`:
  `when` is 0 when the module is loaded and 2 after each save.
- `set()` changes the value in memory. `save()` stores it and calls `start(2)`, so never call
  `save()` from `start()`. It also clears the server's module caches: not for every request.
- `query()` of an undeclared name throws an error.

Another module uses the service through the server's configuration:

```pike
id->conf->call_provider("example-counter", "next", "x");   // 0 when no module offers it
id->conf->get_provider("example-counter")->next("x");      // error when no module offers it
```

## Filters

```pike
// filter.pike
#include <module.h>
inherit "module";

constant module_type = MODULE_FILTER;
constant module_name = "Example: filter";

mapping filter(mapping|int result, RequestID id) {
  if (!mappingp(result)) return 0;                             // 0: no answer, -1: directory
  if (!has_prefix(result->type || "", "text/css")) return 0;   // may have "; charset=..."
  string body = result->data || (result->file && result->file->read());
  return body && result + ([ "data": body + "\n/* example */\n", "file": 0 ]);
}
```

In such a module, `filter()` no longer means Pike's own function. Write `predef::filter()`.

## The request

- `id->variables` has form and query values as strings. A repeated name is joined with
  `"\0"`; `id->real_variables` has the array of values.
- `id->misc` is a mapping for this request, and the way to hand data to a later module.
- `id->not_query` is the path below the server's URL, without the query string. `id->conf` is the
  server.
- `report_debug()`, `report_notice()`, `report_warning()` and `report_error()` take a
  `sprintf` format and write to the debug log.

## Add a module to a server

Put your own modules in `local/modules/`, beside `server/`. That is the first of the two
default module directories. An administrator adds the module and changes its settings in
the administration interface. A running server rewrites its files in `configurations/`, so
edit those only while it is stopped.

Read [references/running-roxen.md](references/running-roxen.md) when you must start a server,
add a module without the interface, or run a script with Roxen's modules.
