type config = {
  program : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_ms : int;
  quiet_ms : int;
}

val config_of_file : string -> config
val run : config -> unit
