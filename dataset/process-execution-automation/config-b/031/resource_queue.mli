type state = Waiting | Active | Cancelling | Completed | Failed | Cancelled

type spec = {
  program : string;
  args : string list;
  cwd : string;
  priority : int;
  resources : (string * int) list;
}

type command =
  | Submit of spec
  | Reprioritize of int * int
  | Pause
  | Resume
  | Cancel of int
  | Inspect of int
  | List
  | Shutdown

type response = Success of Yojson.Safe.t | Error of string

type config = {
  capacities : (string * int) list;
  max_processes : int;
}

val config_of_json : Yojson.Safe.t -> config
val command_of_json : Yojson.Safe.t -> Yojson.Safe.t * command
val run : config -> unit
