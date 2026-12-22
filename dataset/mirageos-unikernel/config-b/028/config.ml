open Mirage

let stack = generic_stackv4v6 default_network
let store = crunch "data"
let server = cohttp_server (conduit_direct stack)

let main =
  foreign
    ~packages:[
      package "lwt";
      package "yojson";
      package "uri";
      package "zarith";
      package "cohttp";
      package "cohttp-lwt";
      package "cohttp-mirage";
      package "mirage-stack";
      package "mirage-kv";
    ]
    "Unikernel.Main"
    (stackv4v6 @-> kv_ro @-> http @-> job)

let () = register "trail_router" [main $ stack $ store $ server]
