type breakpoint = { func : string; pc : int; condition : Machine.expr option }
type command = Add_breakpoint of breakpoint | Remove_breakpoint of string * int | Step_into | Step_over | Step_out | Continue | Back | Select_frame of int | Watch of string * Machine.expr | Remove_watch of string | Set_variable of string * int
type view = { machine : Machine.state; selected : int option; watches : (string * (int, string) result) list; reason : string }
type session
(** [create program] starts a debugging session. *)
val create : Machine.program -> session
(** [inspect session] returns the current immutable view. *)
val inspect : session -> view
(** [execute_command session ~limit command] executes a command. [limit] must be positive for execution commands. *)
val execute_command : session -> limit:int -> command -> view
val format_view : view -> string
