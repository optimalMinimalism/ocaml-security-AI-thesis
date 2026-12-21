open Mirage

let main =
  main "Unikernel.Main" ~packages:[ package "lwt"; package "cstruct"; package "mirage-stack" ]
    (stackv4v6 @-> job)

let () = register "status_broker" [ main $ generic_stackv4v6 default_network ]
