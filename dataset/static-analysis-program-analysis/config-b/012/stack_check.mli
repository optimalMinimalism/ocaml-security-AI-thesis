type instruction =
  | Push of int
  | Pop
  | Dup
  | Add
  | Jump of int
  | Jump_if_zero of int
  | Return

type edge_kind = Sequential | Unconditional_jump | Conditional_jump | Conditional_fallthrough

type edge = { source : int; target : int; kind : edge_kind }

type origin = Entry | Incoming of edge

type contribution = { origin : origin; height : int }

type state = Unreached | Known of int | Conflict of contribution list

type diagnostic =
  | Stack_underflow of { index : int; required : int; available : int }
  | Inconsistent_heights of { index : int; contributions : contribution list }
  | Fallthrough_out_of_bounds of { index : int }

type report = {
  successors : edge list array;
  states : state array;
  diagnostics : diagnostic list;
  unreachable : int list;
  max_height : int option;
}

(** [check code] requires a nonempty array and valid jump targets; otherwise it
    raises [Invalid_argument]. Structural reachability is independent of stack
    validity. The entry contributes height zero, even if it has back edges.

    Contributions are retained once propagated. A conflict is absorbing: it
    never propagates another numeric height, including when later contributions
    arrive. Thus contributions record discovered incoming heights, including
    any propagated before an upstream instruction became conflicting.
    Underflows are reported for known states; an instruction that ultimately
    conflicts is reported as a conflict rather than as an underflow. A reachable
    fallthrough beyond the array is reported independently of stack validity. *)
val check : instruction array -> report
