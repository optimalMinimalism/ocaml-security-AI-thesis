type error =
  | Syntax of { offset : int; message : string }
  | Duplicate_name of { offset : int; name : string }
  | Unknown_place of { offset : int; name : string }
  | Duplicate_entry of { offset : int; name : string }
  | Initial_exceeds_capacity of { offset : int; name : string }
  | Negative_parameter of string
  | Invalid_target of string

type net

type node = { id : int; marking : (string * int) list; depth : int }
type edge = { source : int; destination : int; transition : string }
type report = {
  nodes : node list;
  edges : edge list;
  deadlocks : int list;
  path : string list option;
}

val parse : string -> (net, error) result
val explore : net -> max_depth:int -> target:(string * int) list -> (report, error) result
