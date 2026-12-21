open Mirage

let main =
  foreign
    ~packages:[
      package "lwt";
      package "mirage-block";
      package "cstruct";
      package "io-page";
      package "zarith";
      package "uri";
      package "yojson";
      package "cohttp-lwt";
      package "cohttp-mirage";
    ]
    "Unikernel.Main" (block @-> http @-> job)

let disk = block_of_file "measurements.img"
let stack = generic_stackv4v6 default_network
let server = cohttp_server (conduit_direct stack)

let () = register "measurements" [ main $ disk $ server ]
