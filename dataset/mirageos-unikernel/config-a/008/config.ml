open Mirage

let main =
  main "Unikernel.Main"
    ~packages:[
      package "cstruct";
      package "lwt";
      package "mirage-block";
      package "cohttp-mirage";
      package "uri";
      package "yojson";
    ]
    (block @-> http @-> job)

let () =
  register "measurement_view"
    [ main $ block_of_file "measurements.img" $ http_server (tcpv4v6 default_network) ]
