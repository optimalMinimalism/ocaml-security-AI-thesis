open Mirage

let main =
  main
    ~packages:[
      package "yojson";
      package "uri";
      package "lwt" ~sublibs:["unix"];
      package "mirage-kv";
      package "mirage-kv-mem";
      package "mirage-time";
      package "cohttp-mirage";
    ]
    "Unikernel.Make"
    (time @-> kv_ro @-> http @-> job)

let stack = generic_stackv4v6 default_network
let server = cohttp_server (conduit_direct stack)
let () =
  register "irrigazione" [
    main $ default_time $ kv_ro ~dir:"data" () $ server
  ]
