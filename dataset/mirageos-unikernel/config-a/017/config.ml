open Mirage

let main =
  main "Unikernel.Main"
    (stackv4v6 @-> kv_ro @-> time @-> job)
    ~packages:[
      package "cstruct";
      package "lwt";
      package "mirage-stack";
      package "mirage-kv";
      package "mirage-time";
    ]

let () =
  register "tftp"
    [ main $ generic_stackv4v6 default_network $ kv_ro "data" $ default_time ]
