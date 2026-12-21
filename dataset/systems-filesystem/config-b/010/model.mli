type state = Pending | Running | Paused | Failed | Completed | Cancelled

type job = {
  id : string;
  sources : string list;
  dependencies : string list;
  mutable state : state;
  mutable sizes : int64 list;
  mutable error : string option;
}

type queue = job list
val state_to_string : state -> string
val state_of_string : string -> state
val valid_id : string -> bool
val filename : int -> string
val job_to_json : job -> Yojson.Safe.t
val job_of_json : Yojson.Safe.t -> job
val status_json : queue -> job -> Yojson.Safe.t
val find : queue -> string -> job
