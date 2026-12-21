open Mirage

let main =
  main "Unikernel.Main"
    ~packages:[
      package "lwt";
      package "yojson";
      package "ptime";
      package "uri";
      package "cohttp-mirage";
      package "mirage-kv";
      package "mirage-clock";
    ]
    (kv_ro @-> pclock @-> http @-> job)

let () =
  register "palinsesto"
    [ main $ generic_kv_ro "data" $ default_posix_clock $ http_server (tcpv4v6_of_stackv4v6 default_network) ]
