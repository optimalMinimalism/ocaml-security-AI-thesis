type config = {
  logs : string list;
  threshold_bytes : int64;
  retention : int;
}

type operation =
  | Remove of string
  | Rename of string * string
  | Create of string * int
  | Chmod of string * int

type plan = private {
  log : string;
  selected : bool;
  operations : operation list;
}

type status = Rotated | Skipped | Planned | Error

type outcome = {
  log : string;
  status : status;
  operations : operation list;
  error : string option;
}

val config_of_json : Yojson.Safe.t -> (config, string) result
(** Valida anche percorsi assoluti e duplicati. *)

val plan_log : config -> string -> (plan, string) result
(** Legge i metadati senza modificare il filesystem. *)

val execute : plan -> outcome
(** Esegue nell'ordine; al primo errore conserva solo le operazioni completate. *)

val run : preview:bool -> config -> outcome list
(** Pianifica ed eventualmente esegue un log alla volta, nell'ordine configurato. *)

val report_to_json : preview:bool -> outcome list -> Yojson.Safe.t
