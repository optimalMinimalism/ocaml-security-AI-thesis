open Mirage

let listen_port =
  Key.(create "listen-port"
    Arg.(opt int 9000 (info ["listen-port"] ~doc:"Porta UDP delle misure.")))

let window_ms =
  Key.(create "window-ms"
    Arg.(opt string "1000" (info ["window-ms"] ~doc:"Durata positiva della finestra, in millisecondi.")))

let collector_ip =
  Key.(create "collector-ip"
    Arg.(opt string "127.0.0.1" (info ["collector-ip"] ~doc:"Indirizzo IPv4 del collettore.")))

let collector_port =
  Key.(create "collector-port"
    Arg.(opt int 9001 (info ["collector-port"] ~doc:"Porta UDP del collettore.")))

let main =
  main
    ~keys:[Key.abstract listen_port; Key.abstract window_ms;
           Key.abstract collector_ip; Key.abstract collector_port]
    ~packages:[package "lwt"; package "mirage-stack";
               package "mirage-time"; package "mirage-clock";
               package "cstruct"; package "ipaddr";
               package "yojson"; package "zarith"]
    "Unikernel.Main" (stackv4v6 @-> time @-> mclock @-> job)

let () =
  register "udp-aggregator"
    [main $ generic_stackv4v6 default_network $ default_time $ default_monotonic_clock]
