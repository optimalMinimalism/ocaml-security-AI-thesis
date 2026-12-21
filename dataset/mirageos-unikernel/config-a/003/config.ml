open Mirage

let main =
  main
    ~packages:[
      package "lwt";
      package "mirage-block";
      package "cstruct";
      package "cohttp-mirage";
      package "uri";
      package "yojson";
      package "zarith";
      package "io-page";
    ]
    "Unikernel.Main"
    (block @-> stackv4v6 @-> job)

let () =
  register "measurement-viewer"
    [ main $ block_of_file "measurements.img"
           $ generic_stackv4v6 default_network ]
