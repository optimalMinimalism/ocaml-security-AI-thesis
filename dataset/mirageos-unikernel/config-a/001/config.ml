open Mirage

let port = runtime_arg ~pos:__POS__ "Unikernel.port"
let default_language = runtime_arg ~pos:__POS__ "Unikernel.default_language"

let service =
  main
    ~packages:[
      package "lwt";
      package "mirage-kv";
      package "cohttp-mirage";
      package "uri";
      package "yojson";
      package "cmdliner";
    ]
    ~runtime_args:[port; default_language]
    "Unikernel.Main"
    (kv_ro @-> http @-> job)

let stack = generic_stackv4v6 default_network
let http_server = cohttp_server (conduit_direct stack)

let () =
  register "multilingual_catalog"
    [service $ kv_ro ~mode:`Crunch "data" $ http_server]
