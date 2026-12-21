type choice = Left | Right

type conflict = {
  path : string;
  choice : choice option;
}

type action = Agree | Copy_left_to_right | Copy_right_to_left | Delete_left | Delete_right | Conflict of conflict

type plan_entry = { path : string; action : action }
type report_entry = { path : string; action : action; outcome : string; conflict : conflict option }
type state

val open_state : left:string -> right:string -> state_dir:string -> state
val plan : state -> plan_entry list
val choose : state -> path:string -> choice -> unit
val apply : state -> report_entry list
