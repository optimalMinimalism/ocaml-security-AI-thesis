type config = {
  logs : string list;
  threshold_bytes : int64;
  retention : int;
}

type operation =
  | Delete of string
  | Rename of string * string
  | Create of string * int

type status = Planned | Rotated | Skipped | Error of string

type result = {
  log : string;
  status : status;
  operations : operation list;
}

val config_of_json : Yojson.Safe.t -> config
(** Parse and validate configuration. Raises [Invalid_argument] on invalid input. *)

val plan : config -> string -> result
(** Inspect one log and return its planned operations, or a skipped/error result.
    No filesystem changes are made. *)

val execute : result -> result
(** Execute a planned result in order. On failure, return an error with only
    the completed operations. Results in other states are returned unchanged. *)

val run : preview:bool -> config -> result list
(** Process logs in configuration order. Planning and execution are interleaved
    for each log in normal mode. *)

val json_of_results : result list -> Yojson.Safe.t
