open Mirage

let main =
  main ~packages:[
    package "lwt";
    package "yojson";
    package "uri";
    package "cohttp";
    package "cohttp-mirage";
    package "mirage-stack";
    package "mirage-kv";
  ] "Unikernel.Main" (kv_ro @-> stackv4v6 @-> job)

let () = register "trail_router" [main $ (generic_kv_ro "data") $ generic_stackv4v6 default_network]
