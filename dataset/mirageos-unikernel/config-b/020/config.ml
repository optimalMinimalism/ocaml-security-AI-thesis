open Mirage

let packages = [
  package "lwt";
  package "yojson";
  package "uri";
  package "cohttp";
  package "cohttp-mirage";
  package "mirage-stack";
]

let main =
  main ~packages "Unikernel.Main" (stackv4v6 @-> job)

let () = register "tournament" [main $ generic_stackv4v6 default_network]
