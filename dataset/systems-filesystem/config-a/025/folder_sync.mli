type side = Left | Right

type choice = { selected : side }

type conflict = {
  path : string;
  left_present : bool;
  right_present : bool;
  choice : choice option;
}

type action =
  | Agree
  | Copy of side
  | Delete of side
  | Conflict
  | Unreadable of string

(* Copy s copies FROM s; Delete s deletes ON s. *)
type plan_item = { path : string; action : action }
type plan = { items : plan_item list; conflicts : conflict list }

type outcome = Applied | Already_agreed | Blocked | Failed of string
type report_item = {
  path : string;
  action : action;
  outcome : outcome;
  conflict : conflict option;
}
type report = { results : report_item list; remaining : conflict list }

type t

(* Roots must be absolute existing directories. The state directory is created
   if necessary. All three canonical directories must be disjoint, including
   ancestor/descendant relationships. Fatal configuration or persistence errors
   raise exceptions; apply reports individual collection-operation errors. *)
val open_state : left:string -> right:string -> state_dir:string -> t

(* Ordered by relative path. Updates conflicts, never the baseline or roots. *)
val plan : t -> plan

(* Refreshes the plan, requires a current conflict, and stores both snapshots.
   Choosing an absent side means deletion. *)
val choose : t -> path:string -> side -> conflict

(* Refreshes the plan, continues after individual path failures, and advances
   the baseline only after verifying agreement for that path. *)
val apply : t -> report
