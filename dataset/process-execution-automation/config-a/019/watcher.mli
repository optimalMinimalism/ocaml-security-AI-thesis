type config = {
  program : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_ms : int;
  quiet_ms : int;
}

val load_config : string -> config
val run : config -> unit
