open Mirage

let port =
  Key.(create "port"
         Arg.(opt int 9000
                (info ["port"] ~doc:"Porta UDP del servizio di prenotazione.")))

let stations =
  Key.(create "stations"
         Arg.(opt string "pc1,pc2"
                (info ["stations"]
                   ~doc:"Nomi delle postazioni separati da virgole, senza spazi.")))

let main =
  foreign
    ~keys:[Key.v port; Key.v stations]
    ~packages:[
      package "lwt";
      package "cstruct";
      package "uutf";
      package "mirage-stack";
      package "mirage-clock";
      package "mirage-time";
    ]
    "Unikernel.Main"
    (stackv4v6 @-> mclock @-> time @-> job)

let () =
  register "lab-booking" [
    main $ generic_stackv4v6 default_network $ default_monotonic_clock $ default_time
  ]
