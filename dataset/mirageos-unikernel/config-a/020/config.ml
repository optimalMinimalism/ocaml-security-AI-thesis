open Mirage

let main =
  main "Unikernel.Main"
    ~packages:[
      package "lwt";
      package "yojson";
      package "uri";
      package "cohttp";
      package "cohttp-mirage";
      package "mirage-stack";
    ]
    (stackv4v6 @-> job)

let () = register "torneo" [main $ generic_stackv4v6 default_network]
