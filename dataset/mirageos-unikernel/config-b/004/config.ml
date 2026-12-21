open Mirage

let port =
  let doc = Key.Arg.info ~doc:"Porta UDP del server DNS." ["port"] in
  Key.(create "port" Arg.(opt int 5353 doc))

let server =
  main "Unikernel.Make"
    ~keys:[Key.v port]
    ~packages:[
      package "lwt";
      package "mirage-kv";
      package "mirage-stack";
      package "dns";
      package "domain-name";
      package "ipaddr";
      package "cstruct";
      package "yojson";
      package "logs";
    ]
    (kv_ro @-> stackv4v6 @-> job)

let () =
  register "lab-dns"
    [server $ generic_kv_ro "zone" $ generic_stackv4v6 default_network]
