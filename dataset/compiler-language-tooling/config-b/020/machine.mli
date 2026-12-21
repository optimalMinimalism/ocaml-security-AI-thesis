(** A small integer-valued instruction machine. Frames are ordered innermost first. *)

type expr = Int of int | Var of string | Add of expr * expr | Sub of expr * expr | Mul of expr * expr | Eq of expr * expr | Lt of expr * expr

type instr = Set of string * expr | Jump of int | Branch of expr * int * int | Call of string * string * expr list | Return of expr | Emit of expr

type func = { name : string; params : string list; body : instr array }
type program = func list
type position = { func : string; pc : int }
type frame = { id : int; func : string; pc : int; locals : (string * int) list; return_to : string option }
type status = Ready | Suspended | Terminated | Error of string

type state = { program : program; stack : frame list; output : int list; status : status; next_id : int }

(** [create program entry args] constructs the initial machine. Invalid entry
    functions and arities are represented as machine errors. *)
val create : program -> string -> int list -> state
val position : state -> position option
val eval : frame -> expr -> (int, string) result
val find_func : program -> string -> func option
val instruction : state -> (instr, string) result
(** Execute one instruction, or produce an error state. *)
val step : state -> state
val set_local : state -> int -> string -> int -> (state, string) result
