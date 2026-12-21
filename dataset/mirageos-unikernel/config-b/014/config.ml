open Mirage

let main =
  main ~packages:[
    package "lwt";
    package "cstruct";
    package "mirage-stack";
    package "mirage-clock";
  ]
    ~libraries:["sntp"]
    "Unikernel.Main" (stackv4 @-> pclock @-> job)

let () =
  register "sntp_unikernel"
    [main $ generic_stackv4 default_network $ default_posix_clock]
