(** Reversible debugger. Breakpoints and watches are debugger configuration,
    not machine history. A frame index is zero-based, innermost first. *)
type breakpoint = { func : string; pc : int; condition : Machine.expr option }
type command =
  | Add_breakpoint of breakpoint | Remove_breakpoint of string * int
  | Step_into | Step_over | Step_out | Continue | Back
  | Select_frame of int | Watch of string * Machine.expr | Unwatch of string
  | Set_variable of string * int

type observation = { label : string; value : (int, string) result }
type view = { machine : Machine.state; selected : int option; observations : observation list; reason : string }
type t

(** [create program entry args] starts a debugger session. *)
val create : Machine.program -> string -> int list -> t
(** [execute_command session ~limit command] executes one command and returns
    its view. Forward commands require a strictly positive instruction limit. *)
val execute_command : t -> limit:int -> command -> view
(** [inspect session] returns the current view without executing a command. *)
val inspect : t -> view
val string_of_command : command -> string
val string_of_view : view -> string
