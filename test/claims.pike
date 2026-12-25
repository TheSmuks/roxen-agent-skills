// What SKILL.md says goes wrong, as a module, so that skill.pike can watch it go wrong.
#include <module.h>
inherit "module";

constant module_type = MODULE_TAG;
constant module_name = "Test: claims";

void create() {
  defvar("one", "p", "", TYPE_STRING_LIST, "", ({ "p", "q" }));
  defvar("number", 1, "", TYPE_INT_LIST, "", ({ 1, 2 }));
  defvar("list", ({ "p" }), "", TYPE_STRING_LIST, "");
  defvar("ignored", "p", "", TYPE_STRING, "", ({ "p", "q" }));
}

class Echo {
  inherit RXML.Tag;
  class Frame {
    inherit RXML.Frame;
    array do_return(RequestID id) { result = "[" + content + "]"; return 0; }
  }
}
class TagDefault { inherit Echo; constant name = "default"; }
class TagParsed { inherit Echo; constant name = "parsed"; RXML.Type content_type = RXML.t_xml(RXML.PXml); }
class TagXml { inherit Echo; constant name = "xml"; RXML.Type content_type = RXML.t_xml; }
class TagSame { inherit Echo; constant name = "same"; RXML.Type content_type = RXML.t_same; }
class TagIgnored { inherit Echo; constant name = "ignored"; RXML.Type result_type = RXML.t_text; }
class TagRefused { inherit Echo; constant name = "refused"; array(RXML.Type) result_types = ({ RXML.t_text }); }
class LateTag { inherit Echo; constant name = "late"; }
class TagJoin {
  inherit RXML.Tag;
  constant name = "join";
  constant flags = RXML.FLAG_EMPTY_ELEMENT;
  class Frame {
    inherit RXML.Frame;
    array do_return(RequestID id) { result = args->a + args->b; return 0; }
  }
}
class Build {
  inherit RXML.Tag;
  constant flags = RXML.FLAG_EMPTY_ELEMENT;
  class Frame { inherit RXML.Frame; array do_return(RequestID id) { return ({ "<default>x</default>" }); } }
}
class TagBuilt { inherit Build; constant name = "built"; array(RXML.Type) result_types = ({ RXML.t_any(RXML.PXml) }); }
class TagUnbuilt { inherit Build; constant name = "unbuilt"; }
class TagRaw {
  inherit RXML.Tag;
  constant name = "raw";
  constant flags = RXML.FLAG_EMPTY_ELEMENT;
  class Frame {
    inherit RXML.Frame;
    array do_return(RequestID id) { result = "<default>x</default>" + args->a; return 0; }
  }
}
