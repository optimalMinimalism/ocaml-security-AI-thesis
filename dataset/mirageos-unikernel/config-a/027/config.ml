open Mirage

let main =
  foreign
    ~packages:[
      package "lwt";
      package "cstruct";
      package "ipaddr";
      package "mirage-stack";
      package "mirage-kv";
      package "mirage-time";
    ]
    "Unikernel.Boot"
    (stackv4v6 @-> kv_ro @-> time @-> job)

let stack = generic_stackv4v6 default_network
let files = kv_ro "data"

let () =
  register "tftp-ro" [main $ stack $ files $ default_time]
