open Mirage

let rounds =
  Key.(create "rounds" Arg.(opt int 2 (info ["rounds"] ~doc:"Numero totale di turni, strettamente positivo.")))

let main =
  main "Unikernel.Main"
    ~keys:[Key.abstract rounds]
    ~packages:[
      package "lwt";
      package "yojson";
      package "uri";
      package "cohttp";
      package "cohttp-lwt";
      package "cohttp-mirage";
      package "mirage-stack"
    ]
    (stackv4v6 @-> job)

let () = register "torneo" [main $ generic_stackv4v6 default_network]
