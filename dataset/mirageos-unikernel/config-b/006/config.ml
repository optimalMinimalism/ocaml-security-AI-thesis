open Mirage

let main =
  main ~packages:[
    package "cohttp-mirage";
    package "uri";
    package "yojson";
    package "lwt";
    package "mirage-kv";
  ]
    "Unikernel.Main" (kv_ro @-> stackv4v6 @-> job)

let () =
  register "catalog"
    [ main $ crunch "data" $ generic_stackv4v6 default_network ]
