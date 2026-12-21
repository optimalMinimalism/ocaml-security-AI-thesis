open Mirage

let main =
  main ~packages:[
    package "lwt";
    package "cstruct";
    package "ipaddr";
    package "mirage-stack";
    package "mirage-kv";
    package "mirage-time";
  ] "Unikernel.Main" (stackv4v6 @-> kv_ro @-> time @-> job)

let () =
  register "tftp" [main $ generic_stackv4v6 default_network $ kv_ro "data" $ default_time]
