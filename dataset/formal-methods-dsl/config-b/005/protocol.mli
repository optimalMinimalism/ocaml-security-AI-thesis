type model

type error_kind =
  | Syntax of string
  | Duplicate_name of { scope : string; name : string }
  | Unknown_reference of { scope : string; name : string }
  | Non_positive_capacity of string
  | Invalid_initial_count of { process : string; count : int }
  | Non_positive_limit
  | Repeated_goal_process of string

type error = { offset : int option; kind : error_kind }

(** Offsets are zero-based byte offsets into the source. API validation errors
    have no source offset. *)
val string_of_error : error -> string
val parse : string -> (model, error) result

type goal = {
  process_states : (string * string) list;
  empty_channels : string list;
}

type configuration = {
  id : int;
  states : (string * string) list;
  queues : (string * string list) list;
  completion : bool;
  deadlock : bool;
  satisfies_goal : bool;
}

type edge = {
  source : int;
  target : int;
  process : string;
  transition_index : int;
}

type path = {
  configurations : configuration list;
  steps : edge list;
}

type search_result = Found of path | Absent | Unknown
type exploration_status = Complete | Interrupted

type report = {
  configurations : configuration list;
  edges : edge list;
  status : exploration_status;
  completion : search_result;
  deadlock : search_result;
  objective : search_result;
}

(** Configurations and edges are returned in discovery/encounter order.
    Paths are shortest paths, with ties resolved by declaration order.
    Transition indices are zero-based and local to their process. *)
val explore :
  model -> goal:goal -> max_configurations:int -> (report, error) result
