open Mirage

let main =
  foreign
    ~packages:[
      package "lwt";
      package "yojson";
      package "ptime";
      package "uri";
      package "cohttp-mirage";
      package "mirage-kv";
      package "mirage-clock";
    ]
    "Unikernel.Main"
    (kv_ro @-> pclock @-> http @-> job)

let network = generic_stackv4v6 default_network
let server = cohttp_server (conduit_direct network)
let configuration = crunch "data"

let () =
  register "palinsesto"
    [main $ configuration $ default_posix_clock $ server]
