(** Requires OCaml 5.x and the Unix library. Names are single directory entries. *)

type step_kind = No_change | To_temporary | To_final

type step = {
  document : string;
  source : string;
  destination : string;
  kind : step_kind;
}

type position = { document : string; current_name : string }

type plan

type error = { operation : string; message : string }

type status = Completed | Interrupted of error

type report = {
  completed : step list;
  positions : position list;
  status : status;
}

(** Validate the whole mapping and choose currently unused intermediate names.
    No filesystem changes are made. The directory must not be modified
    concurrently, including between [prepare] and [execute]. *)
val prepare : directory:string -> (string * string) list -> (plan, error) result

(** Planned steps in execution order. *)
val steps : plan -> step list

(** Execute the plan once. On failure, return completed steps and positions;
    no automatic rollback is attempted. *)
val execute : plan -> report
