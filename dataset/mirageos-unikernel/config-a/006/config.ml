open Mirage

let port =
  let doc = Key.Arg.info ~doc:"HTTP listening port." ["port"] in
  Key.(create "port" Arg.(opt int 8080 doc))

let default_language =
  let doc = Key.Arg.info ~doc:"Default message language." ["default-language"] in
  Key.(create "default_language" Arg.(opt string "en" doc))

let main =
  main ~keys:[Key.v port; Key.v default_language]
    ~packages:[
      package "lwt";
      package "mirage-kv";
      package "cohttp-mirage";
      package "uri";
      package "yojson";
    ]
    "Unikernel.Main" (kv_ro @-> stackv4v6 @-> job)

let () = register "catalogue" [main $ generic_kv_ro "data" $ generic_stackv4v6 default_network]
