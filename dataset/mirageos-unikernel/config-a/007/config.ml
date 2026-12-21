open Mirage

let main =
  main "Unikernel.Main"
    ~packages:[ package "yojson"; package "ipaddr"; package "cstruct" ]
    (stackv4v6 @-> time @-> mclock @-> job)

let () = register "lab_aggregator" [ main $ generic_stackv4v6 default_network $ default_time $ default_monotonic_clock ]
