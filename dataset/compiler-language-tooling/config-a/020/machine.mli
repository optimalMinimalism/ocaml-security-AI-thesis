type expr = Int of int | Var of string | Add of expr * expr | Sub of expr * expr | Mul of expr * expr | Eq of expr * expr | Lt of expr * expr
type instruction = Set of string * expr | Jump of int | Branch of expr * int * int | Call of string * string * expr list | Return of expr | Emit of expr
type func = { name : string; params : string list; body : instruction array }
type program = { functions : func list; entry : string; args : int list }
type frame = { id : int; func : string; pc : int; locals : (string * int) list; destination : string option }
type status = Ready | Suspended | Terminated | Error of string
type state = { stack : frame list; output : int list; status : status; next_id : int }

(** [create program] creates the initial machine, or an error state. *)
val create : program -> state
val eval : frame -> expr -> (int, string) result
val instruction : program -> state -> (instruction, string) result
(** [step program state] executes one instruction or transitions to an error. *)
val step : program -> state -> state
val set_local : frame -> string -> int -> frame
