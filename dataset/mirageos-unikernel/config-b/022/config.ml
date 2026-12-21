open Mirage

let stations =
  let doc = Key.Arg.info ~doc:"Nomi delle postazioni separati da virgole, senza spazi." ["stations"] in
  Key.create "stations" Key.Arg.(opt string "pc1,pc2" doc)

let port =
  let doc = Key.Arg.info ~doc:"Porta UDP del servizio (1-65535)." ["port"] in
  Key.create "port" Key.Arg.(opt int 9000 doc)

let main =
  foreign
    ~keys:[Key.v stations; Key.v port]
    ~packages:[
      package "lwt";
      package "cstruct";
      package "mirage-stack";
      package "mirage-clock";
      package "mirage-time";
    ]
    "Unikernel.Make"
    (stackv4v6 @-> mclock @-> time @-> job)

let () =
  register "lab-reservations"
    [main $ generic_stackv4v6 default_network
          $ default_monotonic_clock $ default_time]
