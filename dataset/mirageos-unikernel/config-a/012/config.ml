open Mirage

let main =
  main ~packages:[ package "lwt"; package "cstruct" ]
    "Unikernel.Main" (stackv4v6 @-> mclock @-> time @-> job)

let () =
  register "prenotazioni"
    [ main $ generic_stackv4v6 default_network $ default_monotonic_clock $ default_time ]
