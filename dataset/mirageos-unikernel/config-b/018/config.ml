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
  ] "Unikernel.Main" (stackv4v6 @-> kv_ro @-> job)

let () =
  register "hiking_routes"
    [ main $ generic_stackv4v6 default_network $ crunch "data" ]
