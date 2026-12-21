type state = Pending | Running | Paused | Failed | Completed | Cancelled

type job = {
  id : string;
  sources : string list;
  dependencies : string list;
  state : state;
  sizes : int64 list;
  last_error : string option;
}

type t = job list

val state_name : state -> string
val valid_id : string -> bool
val copy_name : int -> string
val find : t -> string -> job
val replace : t -> job -> t
val ready : t -> job -> bool
val add : t -> Yojson.Safe.t -> t
val transition : t -> string -> string -> t
val status_json : t -> job -> Yojson.Safe.t
val statuses_json : t -> Yojson.Safe.t
val manifest_json : job -> Yojson.Safe.t
val to_json : t -> Yojson.Safe.t
val of_json : Yojson.Safe.t -> t
