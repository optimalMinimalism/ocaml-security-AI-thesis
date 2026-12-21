open Mirage

let main =
  main "Unikernel.Make"
    ~packages:[
      package "lwt";
      package "cstruct";
      package "mirage-stack";
      package "mirage-flow";
      package "uutf";
      package "uucp";
    ]
    (stackv4v6 @-> job)

let () =
  register "tcp_adventure" [main $ generic_stackv4v6 default_network]
