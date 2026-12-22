type breakpoint = {
  function_name : string; index : int; condition : Machine.expr option;
}
type advance = Into | Over | Out | Continue
type command =
  | Add_breakpoint of breakpoint | Remove_breakpoint of string * int
  | Watch of string * Machine.expr | Unwatch of string
  | Select_frame of int | Set_local of string * int
  | Advance of advance * int | Back | Inspect

type observation = { label : string; value : (int, string) result }
type view = {
  status : Machine.status;
  stack : Machine.frame list;
  position : Machine.location option;
  output : int list;
  selected_frame : int option;
  observations : observation list;
  reason : string;
  instructions : int;
  history_depth : int;
}
type t
(** [create program entry args] creates an isolated debugger session. *)
val create : Machine.program -> string -> int list -> t
(** [execute_command session command] updates this session and returns a view.
    Command errors leave the machine unchanged. Advancement limits must be
    positive. Back restores one instruction, fault, or successful edit.
    Breakpoint/watch configuration is not historical. *)
val execute_command : t -> command -> view
(** [inspect session] observes without changing state or recording a command. *)
val inspect : t -> view
(** Chronological deterministic command/event summary, including watch results. *)
val transcript : t -> string
