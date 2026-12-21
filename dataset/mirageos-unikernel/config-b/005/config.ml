open Mirage

let port =
  let doc = Key.Arg.info ~doc:"HTTP API port." ["port"] in
  Key.(create "port" Arg.(opt int 8080 doc))

let concurrency =
  let doc = Key.Arg.info ~doc:"Positive maximum number of active jobs." ["concurrency"] in
  Key.(create "concurrency" Arg.(opt int 1 doc))

let stack = generic_stackv4v6 default_network
let server = cohttp_server (conduit_direct stack)

let main =
  main "Unikernel.Main"
    ~keys:[Key.v port; Key.v concurrency]
    ~packages:[
      package "lwt";
      package "cohttp";
      package "cohttp-lwt";
      package "cohttp-mirage";
      package "mirage-stack";
      package "mirage-time";
      package "tcpip";
      package "cstruct";
      package "ipaddr";
      package "uri";
      package "yojson"
    ]
    (time @-> stackv4v6 @-> http @-> job)

let () = register "lab_dispatcher" [main $ default_time $ stack $ server]
