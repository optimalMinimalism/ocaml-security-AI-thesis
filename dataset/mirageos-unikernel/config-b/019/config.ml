open Mirage

let broker =
  main "Unikernel.Main"
    ~packages:[ package "lwt"; package "cstruct"; package "mirage-stack" ]
    (stackv4v6 @-> job)

let () = register "status_broker" [ broker $ generic_stackv4v6 default_network ]
