type state = Pending | Running | Paused | Failed | Completed | Cancelled

type job = {
  id : string;
  sources : string list;
  dependencies : string list;
  state : state;
  sizes : int64 list;
  error : string option;
}

val state_to_string : state -> string
val state_of_string : string -> state
val valid_id : string -> bool
val to_json : job -> Yojson.Basic.t
val of_json : Yojson.Basic.t -> job
val status_json : job list -> job -> Yojson.Basic.t
