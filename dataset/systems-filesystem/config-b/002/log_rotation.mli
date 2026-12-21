type config = {
  logs : string list;
  threshold_bytes : int64;
  retention : int;
}

type operation =
  | Delete of string
  | Rename of string * string
  | Create of string * int

type plan

type planning_result =
  | Skipped
  | Planned of plan
  | Planning_error of string

type execution_result = {
  completed : operation list;
  failed_operation : operation option;
  error : string option;
}

val config_of_json : Yojson.Safe.t -> (config, string) result
val plan_log : config -> string -> planning_result
val operations : plan -> operation list
val execute : plan -> execution_result
(** Stops on the first failure without rollback. *)
val run : preview:bool -> config -> Yojson.Safe.t
(** Processes logs in configuration order; normal mode plans and executes each
    log before inspecting the next. Preview never modifies the filesystem. *)
