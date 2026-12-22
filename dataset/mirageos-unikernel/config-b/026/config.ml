open Mirage

let stack = generic_stackv4v6 default_network

let main =
  foreign
    ~packages:[ package "lwt"; package "cstruct"; package "mirage-stack" ]
    "Unikernel.Main"
    (stackv4v6 @-> job)

let () = register "unit-converter" [ main $ stack ]
