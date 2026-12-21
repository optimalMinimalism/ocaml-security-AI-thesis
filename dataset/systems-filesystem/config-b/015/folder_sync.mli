type choice = Left | Right

type conflict = {
  path : string;
  choice : choice option;
}

type action = Agree | Copy_left_to_right | Copy_right_to_left | Delete_left | Delete_right | Conflict of conflict

type plan_entry = { path : string; action : action }
type plan = plan_entry list

type outcome = Applied | Failed of string | Unresolved
type report_entry = { path : string; action : action; outcome : outcome }
type report = { entries : report_entry list; conflicts : conflict list }

type state

val open_state : left:string -> right:string -> state_dir:string -> state
val plan : state -> plan
val choose : state -> path:string -> choice -> unit
val apply : state -> report
