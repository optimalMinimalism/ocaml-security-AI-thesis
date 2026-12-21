open Mirage

let main =
  main ~packages:[
    package "mirage-block";
    package "cstruct";
    package "cohttp-mirage";
    package "uri";
    package "yojson";
  ]
    "Unikernel.Main" (block @-> stackv4v6 @-> job)

let () =
  register "measurements" [main $ block_of_file "measurements.img" $ generic_stackv4v6 default_network]
