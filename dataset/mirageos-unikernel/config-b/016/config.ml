open Mirage

let service =
  main ~packages:[ package "lwt"; package "cstruct"; package "mirage-stack" ]
    "Unikernel.Main" (stackv4v6 @-> job)

let () =
  register "unit_converter" [ service $ generic_stackv4v6 default_network ]
