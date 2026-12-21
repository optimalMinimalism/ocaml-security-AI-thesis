open Mirage

let main =
  main ~packages:[
    package "lwt";
    package "yojson";
    package "ptime";
    package "uri";
    package "cohttp-mirage";
    package "mirage-kv";
    package "mirage-clock";
  ]
    ~libraries:["palinsesto"]
    "Unikernel.Main" (kv_ro @-> pclock @-> stackv4v6 @-> job)

let () =
  register "palinsesto"
    [main $ generic_kv_ro "data" $ default_posix_clock $ generic_stackv4v6 default_network]
