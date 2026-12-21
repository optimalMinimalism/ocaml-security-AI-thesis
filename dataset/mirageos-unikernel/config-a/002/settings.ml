open Cmdliner

let listen_port =
  Arg.(value & opt int 9000 &
       info ["listen-port"] ~docv:"PORT" ~doc:"Porta UDP delle misure.")

let window_ms =
  Arg.(value & opt string "1000" &
       info ["window-ms"] ~docv:"MILLISECONDS"
         ~doc:"Durata positiva della finestra, in millisecondi interi.")

let collector_ip =
  Arg.(value & opt string "127.0.0.1" &
       info ["collector-ip"] ~docv:"IPV4" ~doc:"Indirizzo IPv4 del collettore.")

let collector_port =
  Arg.(value & opt int 9001 &
       info ["collector-port"] ~docv:"PORT" ~doc:"Porta UDP del collettore.")
