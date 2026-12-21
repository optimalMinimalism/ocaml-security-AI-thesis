type instruction =
  | Push of int
  | Pop
  | Dup
  | Add
  | Jump of int
  | Jump_if_zero of int
  | Return

type edge_kind = Sequential | Jump_edge | Conditional_jump | Conditional_fallthrough

type edge = { source : int; target : int; kind : edge_kind }

type contribution = { edge : edge option; height : int }
(** [edge = None] denotes the initial entry at instruction zero. *)

type state = Unreached | Known of int | Conflict of contribution list

type diagnostic =
  | Underflow of { index : int; required : int; available : int }
  | Height_conflict of { index : int; contributions : contribution list }
  | Falls_off_end of { index : int }

type report = {
  successors : edge list array;
  states : state array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

val check : instruction array -> report
(** The array must be nonempty and all jump targets must be valid indices.
    Invalid inputs raise [Invalid_argument]. States describe heights established
    by analysis; structural reachability is reported separately. *)
