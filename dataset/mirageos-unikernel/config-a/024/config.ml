open Mirage

let main =
  foreign
    ~packages:[
      package "cstruct";
      package "lwt";
      package "mirage-stack";
      package "mirage-clock";
    ]
    "Unikernel.Main"
    (stackv4 @-> pclock @-> job)

let stack = generic_stackv4 default_network

let () =
  register "sntp" [main $ stack $ default_posix_clock]
