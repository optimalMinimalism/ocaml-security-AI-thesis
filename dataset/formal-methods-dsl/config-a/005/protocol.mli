(** All indices and source offsets start at zero. *)
type error_kind =
  | Syntax_error of string
  | Duplicate_name of { scope : string; name : string }
  | Unknown_reference of { scope : string; name : string }
  | Invalid_capacity of string
  | Invalid_initial_count of { process : string; count : int }
  | Invalid_limit of int
  | Repeated_goal_process of string

type error = { offset : int option; kind : error_kind }
val string_of_error : error -> string

type model
val parse : string -> (model, error) result

type goal = {
  process_states : (string * string) list;
  empty_channels : string list;
}

type action = Tau | Send of string * string | Recv of string * string

type configuration = {
  id : int;
  states : (string * string) list;
  channels : (string * string list) list;
}

type edge = {
  source : int;
  target : int;
  process : string;
  transition_index : int;
  action : action;
}

type path = {
  configurations : configuration list;
  steps : edge list;
}

type search_result = Found of path | Absent | Unknown

type classification = {
  configuration : configuration;
  completion : bool;
  deadlock : bool;
  satisfies_goal : bool;
}

type exploration_status = Complete | Interrupted

type report = {
  configurations : classification list;
  edges : edge list;
  status : exploration_status;
  completion : search_result;
  deadlock : search_result;
  goal : search_result;
}

(** Breadth-first exploration. Discovery order and paths are deterministic.
    Configurations are classified on discovery, including unexpanded ones.
    Edges are recorded when examined during expansion; an interrupted report
    can therefore omit outgoing edges of discovered configurations. *)
val explore : model -> goal:goal -> max_configurations:int -> (report, error) result
