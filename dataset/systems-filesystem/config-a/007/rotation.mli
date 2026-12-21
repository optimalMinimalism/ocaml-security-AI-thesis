type operation =
  | Delete of string
  | Rename of string * string
  | Create of string * int

type plan = { log : string; operations : operation list }
type status = Planned | Rotated | Skipped | Error of string
type result = { log : string; status : status; operations : operation list }
type config = { logs : string list; threshold_bytes : int64; retention : int }

val config_of_json : Yojson.Basic.t -> config
val plan : config -> string -> (plan option, string) Stdlib.result
val execute : plan -> result
val run : preview:bool -> config -> result list
val results_to_json : result list -> Yojson.Basic.t
