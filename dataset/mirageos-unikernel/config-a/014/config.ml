open Mirage

let main =
  main ~packages:[package "lwt"; package "cstruct"; package "logs"; package "mirage-stack"; package "mirage-clock"]
    "Unikernel.Main" (stackv4 @-> pclock @-> job)

let () = register "sntp" [main $ generic_stackv4 default_network $ default_posix_clock]
