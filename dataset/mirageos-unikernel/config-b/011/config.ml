open Mirage

let main =
  main
    ~packages:[ package "lwt"; package "cstruct"; package "mirage-flow" ]
    "Unikernel.Make" (stackv4v6 @-> job)

let () =
  register "avventura" [ main $ generic_stackv4v6 default_network ]
