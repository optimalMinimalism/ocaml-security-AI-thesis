open Mirage

let main =
  main "Unikernel.Main"
    ~packages:[ package "lwt"; package "cstruct"; package "mirage-stack" ]
    (stackv4v6 @-> job)

let () = register "unit_converter" [ main $ generic_stackv4v6 default_network ]
