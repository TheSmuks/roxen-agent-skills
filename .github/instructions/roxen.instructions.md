---
applyTo: "**/*.pike,**/*.rxml,**/*.inc,**/*.rjs,**/modules/**"
---

# Roxen Working Rules

For code that runs in [Roxen WebServer](https://www.roxen.com/). They hold in Roxen 8.3.806, 6.3
and 6.1. The full text is the skill in `skills/roxen-modules/`, where it is installed.

- Find modules by `constant module_type`. It is a bit field, such as
  `MODULE_LOCATION | MODULE_TAG`. Write `inherit "module";`, without `.pike`.
- The server finds callbacks by exact name, for example `find_file(string path, RequestID id)`,
  `filter(mapping|int result, RequestID id)` and `first_try(RequestID id)`. A misspelt one is
  never called, and nothing is logged.
- `find_file()` returns a mapping such as `Roxen.http_string_answer(text, type)`, a file object,
  -1 for a directory, or 0 for "not mine". A returned string gives a 404.
- GET answers stay in a RAM cache for up to 300 seconds. Include `<roxen.h>` and call `NOCACHE()`
  or `CACHE(seconds)` when the answer changes over time.
- The class of an RXML tag must be named `Tag*`. A class named `GreetTag` is skipped without a
  message.
- The body of a tag is evaluated by default. Setting `content_type` to a type without
  `(RXML.PXml)` turns that off.
- A tag's `result` goes into the page as it is. Use `Roxen.html_encode_string()` on arguments and
  on form values.
- Read settings with `query()` where you use them, or in `start()`. In `create()` they still have
  their default values.
- Before you edit a source file, check its encoding with `file` and keep it. Most are ISO-8859-1.
