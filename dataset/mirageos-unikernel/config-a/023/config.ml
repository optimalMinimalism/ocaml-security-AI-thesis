open Mirage

let main =
  main "Unikernel.Main"
    ~packages:[
      package "lwt";
      package "yojson";
      package "ptime";
      package "uri";
      package "cohttp-lwt";
      package "cohttp-mirage";
      package "mirage-kv";
      package "mirage-clock";
    ]
    (kv_ro @-> pclock @-> http @-> job)

let stack = generic_stackv4v6 default_network
let server = cohttp_server (conduit_direct stack)
let configuration = crunch "data"

let () =
  register "palinsesto" [main $ configuration $ default_posix_clock $ server]
