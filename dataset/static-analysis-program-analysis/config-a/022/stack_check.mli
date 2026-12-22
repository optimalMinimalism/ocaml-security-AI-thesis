type instruction =
  | Push of int
  | Pop
  | Dup
  | Add
  | Jump of int
  | Jump_if_zero of int
  | Return

type edge_kind =
  | Sequential
  | Unconditional_jump
  | Conditional_taken
  | Conditional_fallthrough

type edge = {
  source : int;
  target : int;
  kind : edge_kind;
}

type origin = Entry | Incoming of edge

type contribution = {
  origin : origin;
  height : int;
}

type height_state = Unreached | Known of int | Conflict

type diagnostic =
  | Underflow of { index : int; required : int; available : int }
  | Inconsistent_height of { index : int; incoming : contribution list }
  | Fallthrough_past_end of { index : int }

type report = {
  successors : edge list array;
  states : height_state array;
  incoming : contribution list array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

(** [check code] starts with an empty stack at index zero.
    Raises [Invalid_argument] for an empty array or an invalid jump target.

    Structural reachability is independent of stack propagation.
    [Unreached] means no numerical contribution reached an instruction;
    it does not necessarily mean structurally unreachable.

    Contributions are monotone evidence: once an incoming edge has supplied
    a height, that contribution is retained, including if its source later
    becomes conflicting. Conflict is absorbing and emits no further numeric
    heights. The work queue uses FIFO order and the successor order exposed
    in [successors], making propagation deterministic.

    [incoming] includes the virtual entry contribution of height zero.
    Diagnostics and [unreachable] are sorted by instruction index.
    [max_height] is present exactly when there are no diagnostics. *)
val check : instruction array -> report
