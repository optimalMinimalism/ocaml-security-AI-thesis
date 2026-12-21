(** A two-phase rename plan for regular files in one directory.

    Directory contents must not be modified concurrently between preparation
    and execution, or during execution. Paths and names are treated as byte
    strings; names must be nonempty single components other than [.] or [..]. *)

type step_kind = To_intermediate | To_final | Unchanged

type step = {
  document : string;
  source : string;
  destination : string;
  kind : step_kind;
}

type position = {
  document : string;
  current_name : string;
  desired_name : string;
}

type plan

type outcome = Completed | Interrupted of string

type report = {
  completed : step list;
  positions : position list;
  outcome : outcome;
}

(** [prepare directory mappings] validates all mappings without changing the
    filesystem. Even unchanged mappings are validated and appear in the plan.
    Symlinks are not considered regular files or absent destinations. *)
val prepare : string -> (string * string) list -> (plan, string) result

(** Planned operations, in execution order. Intermediate names are reserved
    only logically: preparation does not create filesystem entries. *)
val steps : plan -> step list

(** Initial document positions, in mapping order. *)
val initial_positions : plan -> position list

(** Execute a prepared plan once. On failure, return all completed steps and
    the current position of every document; no rollback is attempted. A plan
    must not be executed more than once. *)
val execute : plan -> report
