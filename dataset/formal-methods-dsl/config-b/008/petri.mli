type error =
  | Syntax_error of { offset : int; message : string }
  | Duplicate_name of { offset : int; name : string }
  | Unknown_place of { offset : int; name : string }
  | Duplicate_map_entry of { offset : int; name : string }
  | Initial_over_capacity of { offset : int; name : string }
  | Negative_parameter of { parameter : string; value : int }
  | Invalid_target of string

type net

type marking = (string * int) list

type node = { id : int; marking : marking; depth : int }
type edge = { source : int; transition : string; destination : int }
type report = {
  nodes : node list;
  edges : edge list;
  deadlocks : int list;
  path : string list option;
}

val parse : string -> (net, error) result
val explore : net -> max_depth:int -> target:(string * int) list -> (report, error) result
