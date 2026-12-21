open Mirage

let packages = [
  package "lwt";
  package "cstruct";
  package "ipaddr";
  package "yojson";
  package "mirage-stack";
  package "mirage-time";
  package "mirage-clock";
]

let aggregator =
  main ~packages "Unikernel.Main" (stackv4v6 @-> time @-> mclock @-> job)

let () = register "lab_aggregator" [aggregator $ generic_stackv4v6 default_network $ default_time $ default_monotonic_clock]
