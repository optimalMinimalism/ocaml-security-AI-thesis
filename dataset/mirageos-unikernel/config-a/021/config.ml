open Mirage

let port =
  let doc = Key.Arg.info ~doc:"Porta TCP dell'avventura." ["port"] in
  Key.(create "port" Arg.(opt int 2323 doc))

let adventure =
  main "Unikernel.Make"
    ~keys:[Key.v port]
    ~packages:[
      package "lwt";
      package "cstruct";
      package "mirage-flow";
      package "mirage-stack";
    ]
    (stackv4v6 @-> job)

let () =
  register "avventura" [adventure $ generic_stackv4v6 default_network]
