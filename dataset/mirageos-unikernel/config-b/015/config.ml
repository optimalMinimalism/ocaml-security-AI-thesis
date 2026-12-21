open Mirage

let packages = [
  package "yojson";
  package "cohttp-mirage";
  package "uri";
]

let main =
  main ~packages "Unikernel.Main"
    (kv_ro @-> kv_rw @-> time @-> http @-> job)

let () =
  register "irrigazione"
    [main $ generic_kv_ro "configurazione" $ generic_kv_rw "dati" $ default_time $ http_server default_network]
