open Mirage

let port =
  let doc = Key.Arg.info ~doc:"Porta TCP del server." ["port"] in
  Key.(create "port" Arg.(opt int 2323 doc))

let main =
  main ~keys:[Key.v port]
    ~packages:[package "lwt"; package "cstruct";
               package "mirage-stack"; package "mirage-flow"]
    "Unikernel.Make" (stackv4v6 @-> job)

let () = register "avventura" [main $ generic_stackv4v6 default_network]
