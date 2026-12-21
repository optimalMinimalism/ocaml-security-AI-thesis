open Mirage

let port = runtime_arg ~pos:__POS__ "Runtime.port"

let main =
  main "Unikernel.Main"
    ~runtime_args:[ port ]
    ~packages:[
      package "dns";
      package "domain-name";
      package "ipaddr";
      package "cstruct";
      package "yojson";
      package "logs";
      package "lwt";
      package "mirage-kv";
      package "mirage-stack";
    ]
    (kv_ro @-> stackv4v6 @-> job)

let () =
  register "lab-dns"
    [ main $ kv_ro "zone" $ generic_stackv4v6 default_network ]
