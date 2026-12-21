open Mirage

let main =
  main
    ~packages:[
      package "lwt";
      package "mirage-stack";
      package "mirage-time";
      package "mirage-clock";
      package "cstruct";
      package "ipaddr";
      package "yojson";
      package "zarith";
      package "cmdliner";
      package "logs";
    ]
    ~runtime_args:[
      runtime_arg ~pos:__POS__ "Settings.listen_port";
      runtime_arg ~pos:__POS__ "Settings.window_ms";
      runtime_arg ~pos:__POS__ "Settings.collector_ip";
      runtime_arg ~pos:__POS__ "Settings.collector_port";
    ]
    "Unikernel.Main"
    (stackv4v6 @-> time @-> mclock @-> job)

let () =
  register "lab_aggregator"
    [ main $ generic_stackv4v6 default_network $ default_time $ default_monotonic_clock ]
