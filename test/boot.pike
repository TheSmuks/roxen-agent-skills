// Runs a script against Roxen's own Roxen.pmod, RXML.pmod, prototypes.pike and module.pike in
// plain Pike, without a server, port or MySQL. It defines the names that the loader would
// define. Only the global `roxen` object, the configuration and DBManager are stand-ins.
//
//   cd <roxen>/server
//   pike -Metc/modules -Ietc/include -Ibase_server -Pbase_server -P. <here>/boot.pike script.pike
//
// The script is an object with `int run(array(string) args)`.
inherit "base_server/roxenloader.pike";

// Answers every name it lacks with a function that returns 0.
class Any {
  mixed none(mixed ... args) { return 0; }
  mixed `[](string name) { mixed v = ::`[](name, this, 2); return undefinedp(v) ? none : v; }
  mixed `->(string name) { return `[](name); }
}

class Conf {
  inherit Any;
  constant is_configuration = 1;
  string name = "Test";
  mapping rx = ([]), otomod = ([]), cache_status = ([]);
  array(object) saved = ({});
  mixed query(string var) {
    return ([ "URLs": ({ "http://*:80/" }), "max_priority": 9, "compat_level": "6.1" ])[var];
  }
  int save_one(object module) { saved += ({ module }); return 1; }
  object provider;   // offers every service, when set
  object get_provider(string service) { return provider; }
  array(object) get_providers(string service) { return provider ? ({ provider }) : ({}); }
  mixed call_provider(string service, string fun, mixed ... args) { return provider && provider[fun](@args); }
  array map_providers(string service, string fun, mixed ... args) { return get_providers(service)[fun](@args); }
}

class RoxenStub {
  inherit Any;
  mapping urls = ([]), config = ([]);
  array configurations = ({});
  object bootstrap_info = Thread.Local(), locale = Thread.Local();
  string filename(mixed p) { return sprintf("%O", p); }
  mixed get_locale() { return "eng"; }
}

int main(int argc, array(string) argv) {
  object stub = RoxenStub(), conf = Conf();
  function none = lambda(mixed ... args) { return 0; };
  mapping names = ([
    "roxenloader": this_object(), "roxen": stub, "roxenp": lambda() { return stub; },
    "Master": master(), "ErrorContainer": ErrorContainer, "_cur_rxml_context": Thread.Local(),
    "LocaleString": typeof(da_String_type), "Stat": typeof(da_Stat_type),
    "roxen_product_name": "Roxen", "roxen_release": "x", "roxen_dist_version": "x",
    "roxen_dist_os": "x", "roxen_is_cms": 0, "roxen_product_code": "x",
    "ST_SIZE": 1, "ST_MTIME": 3, "ST_CTIME": 4, "r_rm": rm, "r_mv": mv, "r_file_stat": file_stat,
    "capitalize": String.capitalize, "Privs": class { void create(mixed ... args) {} },
    "connect_to_my_mysql": none, "clear_connect_to_my_mysql_cache": none, "init_logger": none,
    "euid_egid_lock": Thread.Mutex(), "roxen_popen": popen, "perror": roxen_perror,
    "callablep": lambda(mixed f) { return functionp(f) || programp(f); },
    "http_decode_string": _Roxen.http_decode_string,
    "CacheEntry": class {}, "DBManager": Any(), "TEST_CONF": conf, "TEST_ANY": Any,
  ]);
  foreach (({ "isodate", "open", "lopen", "roxen_path", "roxen_version", "lfile_stat",
              "lfile_path", "lget_dir", "roxen_perror", "mkdirhier", "mark_fd", "r_cp",
              "r_get_dir", "r_is_file", "r_is_dir", "r_is_link", "r_exist", "r_read_bytes",
              "get_cvs_id", "add_cvs_ids", "spawne", "popen", "parse_html", "parse_html_lines",
              "verify_password", "crypt_password", "utf8_string" }), string name)
    if (this_object()[name]) names[name] = this_object()[name];
  foreach (({ "debug", "notice", "warning", "error", "fatal", "warning_sparsely",
              "error_sparsely" }), string level)
    names["report_" + level] = lambda(string s, mixed ... args) { werror(s, @args); };
  foreach (({ "set", "lookup", "peek", "remove", "expire", "clear", "entries", "indices",
              "expire_by_prefix", "clear_deltas" }), string name)
    names["cache_" + name] = none;
  foreach (({ "hsv_to_rgb", "rgb_to_hsv", "parse_color", "color_name" }), string name)
    names[name] = master()->resolv("Colors." + name);
  foreach (names; string name; mixed value) add_constant(name, value);

  object prototypes = (object)"base_server/prototypes.pike";
  foreach (indices(prototypes), string name)
    if (!prototypes->ignore_identifiers[name]) add_constant(name, prototypes[name]);
  prototypes->Roxen = master()->resolv("Roxen");
  if (!prototypes->Roxen || !master()->resolv("RXML.refs")) exit(1, "Roxen did not load\n");
  stub->bootstrap_info->set(({ conf, "test#0" }));
  return ((object)combine_path(getcwd(), argv[1]))->run(argv[2..]);
}
