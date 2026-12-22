open Mirage

let service =
  main "Unikernel.Main"
    ~packages:[ package "lwt"; package "cstruct"; package "mirage-stack" ]
    (stackv4v6 @-> job)

let () =
  register "unit-converter"
    [ service $ generic_stackv4v6 default_network ]
