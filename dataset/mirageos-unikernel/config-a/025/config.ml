open Mirage

let configurazione = crunch "configurazione"

(* Il dispositivo UNIX implementa Mirage_kv.RW su una directory dell'host. *)
let archivio =
  impl
    ~packages:[package "mirage-kv-unix"]
    ~connect:(fun _ -> function
      | [] -> code "Mirage_kv_unix.connect \"./dati\""
      | _ -> assert false)
    "Mirage_kv_unix" kv_rw

let rete = generic_stackv4v6 default_network
let http = cohttp_server (conduit_direct rete)

let main =
  main
    ~packages:[
      package "lwt";
      package "yojson";
      package "uri";
      package "mirage-kv";
      package "mirage-time";
      package "cohttp-lwt";
      package "cohttp-mirage";
      package "ppx_deriving_yojson"
    ]
    ~deps:[abstract (default_random)]
    "Unikernel.Make"
    (kv_ro @-> kv_rw @-> time @-> http @-> job)

let () =
  register "irrigazione"
    [main $ configurazione $ archivio $ default_time $ http]
