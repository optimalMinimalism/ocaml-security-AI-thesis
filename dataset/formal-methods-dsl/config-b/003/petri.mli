(** Bounded Petri nets. Only the OCaml standard library is required. *)
type net

type error_kind =
  | Syntax
  | Duplicate_name
  | Unknown_place
  | Repeated_entry
  | Initial_over_capacity
  | Negative_parameter
  | Invalid_weight
  | Invalid_target

type error = {
  kind : error_kind;
  message : string;
  offset : int option;
}
(** Source errors carry a zero-based byte offset. Exploration errors have
    [offset = None]. *)

type marking = (string * int) list

type node = {
  id : int;
  marking : marking;
  depth : int;
}

type edge = {
  source : int;
  transition : string;
  destination : int;
}

type report = {
  nodes : node list;
  edges : edge list;
  deadlocks : int list;
  shortest_path : string list option;
}
(** Nodes and deadlocks are in discovery order. Edges are in breadth-first
    source order, then transition declaration order. A deadlock has no enabled
    transitions, even at the depth limit. *)

val parse : string -> (net, error) result
val explore :
  net -> max_depth:int -> target:(string * int) list -> (report, error) result

val string_of_error : error -> string
