open Mirage

let rounds =
  let doc = Key.Arg.info ~doc:"Total number of rounds (strictly positive)." ["rounds"] in
  Key.(create "rounds" Arg.(required int doc))

let main =
  main "Unikernel.Main"
    ~keys:[Key.v rounds]
    ~packages:[package "lwt"; package "yojson"; package "uri";
               package "cohttp"; package "cohttp-lwt";
               package "cohttp-mirage"; package "mirage-stack"]
    (stackv4v6 @-> http @-> job)

let stack = generic_stackv4v6 default_network
let server = cohttp_server (conduit_direct stack)
let () = register "local-tournament" [main $ stack $ server]
