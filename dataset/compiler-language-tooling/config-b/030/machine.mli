(** Immutable instruction machine. Stack order is innermost first. *)
type expr = Int of int | Var of string | Add of expr * expr
          | Sub of expr * expr | Mul of expr * expr
          | Eq of expr * expr | Lt of expr * expr
type instruction = Set of string * expr | Jump of int
                 | Branch of expr * int * int
                 | Call of string * string * expr list
                 | Return of expr | Emit of expr
type func = { name : string; params : string list; body : instruction array }
type program = func list
type location = { function_name : string; index : int }
type diagnostic = { position : location option; message : string }
type status = Ready | Suspended | Terminated of int | Error of diagnostic
type frame = private {
  id : int; function_name : string; pc : int;
  locals : (string * int) list; return_to : string option;
}
type t

(** [create program entry arguments] copies instruction arrays. Invalid entry
    function or arity produces an error state. *)
val create : program -> string -> int list -> t
val frames : t -> frame list
val output : t -> int list
val status : t -> status
val location : t -> location option
val current_instruction : t -> (instruction, string) result
val eval : frame -> expr -> (int, string) result
(** Execute exactly one instruction, or transition to an error. Terminal
    and error states are unchanged. *)
val step : t -> t
val suspend : t -> t
(** Modify an existing local in a suspended state, without executing code. *)
val set_local : t -> int -> string -> int -> (t, string) result
