open Mirage

let main =
  main "Tftp_server.Unikernel.Main"
    ~local_libs:["tftp_server"]
    ~packages:[
      package "lwt";
      package "cstruct";
      package "ipaddr";
      package "mirage-stack";
      package "mirage-kv";
      package "mirage-time";
    ]
    (stackv4v6 @-> kv_ro @-> time @-> job)

let stack = generic_stackv4v6 default_network
let files = kv_ro "data"

let () =
  register "tftp" [main $ stack $ files $ default_time]
