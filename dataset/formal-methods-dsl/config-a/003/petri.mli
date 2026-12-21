(** Reti di Petri limitate dalle capacità dei posti. Solo libreria standard. *)
type error_kind =
  | Syntax_error
  | Duplicate_name of string
  | Unknown_place of string
  | Repeated_map_entry of string
  | Negative_parameter of string
  | Nonpositive_weight of string
  | Initial_over_capacity of string
  | Duplicate_target of string
  | Incomplete_target of string list
  | Target_over_capacity of string

type error = {
  kind : error_kind;
  offset : int option; (** Offset in byte, a partire da zero, per errori di sorgente. *)
  message : string;
}

type net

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

val parse : string -> (net, error) result
val explore :
  net -> max_depth:int -> target:(string * int) list -> (report, error) result
val string_of_error : error -> string
