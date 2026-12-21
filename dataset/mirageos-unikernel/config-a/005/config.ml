open Mirage

let api_port =
  Key.(create "api-port" Arg.(opt int 8080 (info ["api-port"] ~doc:"HTTP API port")))

let concurrency =
  Key.(create "concurrency" Arg.(opt int 1 (info ["concurrency"] ~doc:"Maximum number of active jobs")))

let main =
  foreign
    ~keys:[Key.v api_port; Key.v concurrency]
    ~packages:[package "lwt"; package "cohttp-mirage"; package "mirage-stack";
               package "mirage-time"; package "cstruct"; package "ipaddr";
               package "uri"; package "yojson"]
    "Unikernel.Main" (stackv4v6 @-> time @-> http @-> job)

let stack = generic_stackv4v6 default_network
let () =
  register "lab_orchestrator"
    [main $ stack $ default_time $ http_server (conduit_direct stack)]
