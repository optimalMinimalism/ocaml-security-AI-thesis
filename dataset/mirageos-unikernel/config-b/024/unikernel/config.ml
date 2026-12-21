open Mirage

let stack = generic_stackv4v6 default_network

let main =
  foreign
    ~packages:[ package "sntp-responder" ]
    "Unikernel.Main"
    (stackv4v6 @-> pclock @-> job)

let () = register "sntp" [ main $ stack $ default_posix_clock ]
