type breakpoint = { function_name : string; index : int; condition : Machine.expr option }
type command = Add_breakpoint of breakpoint | Remove_breakpoint of string * int
             | Clear_breakpoints | Step_into | Step_over | Step_out | Continue
             | Back | Select_frame of int | Watch of string * Machine.expr
             | Unwatch of string | Set_local of string * int
type stop_reason = Initial | Configured | Selected | Modified | Rewound
                 | No_history | Completed of int | Breakpoint of Machine.position
                 | Limit of int | Ended of int | Fault of Machine.diagnostic
                 | Command_error of string | Breakpoint_error of Machine.position * string
type observation = { label : string; expression : Machine.expr; value : (int, string) result }
type view = { stack : Machine.frame list; position : Machine.position option;
              output : int list; status : Machine.status; selected_frame : int option;
              observations : observation list; reason : stop_reason; history_depth : int }
type t
(** [create ~limit functions ~entry ~arguments] returns a fresh session.
    Raises Invalid_argument if [limit <= 0]. The budget applies separately to
    every advancement command. Configuration survives Back. *)
val create : limit:int -> Machine.func list -> entry:string -> arguments:int list -> t
(** Pure API: returns the updated session and its complete view. Command and
    watch errors never change the machine. Frame selection uses frame IDs. *)
val execute_command : t -> command -> t * view
(** Evaluates all watches in the selected frame without changing the session. *)
val inspect : t -> view
val render_view : view -> string
(** One deterministic command/view pair per line, in invocation order. *)
val transcript : t -> string
