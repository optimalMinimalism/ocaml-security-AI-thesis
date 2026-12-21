open Mirage

let main =
  main "Unikernel.Main"
    ~packages:[ package "lwt"; package "cstruct"; package "mirage-stack";
                package "mirage-clock"; package "mirage-time" ]
    (stackv4v6 @-> mclock @-> time @-> job)

let () =
  register "prenotazioni"
    [ main $ generic_stackv4v6 default_network $ default_monotonic_clock $ default_time ]
