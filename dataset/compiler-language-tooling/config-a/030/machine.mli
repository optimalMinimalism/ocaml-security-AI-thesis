(** Immutable instruction machine. Frames are ordered innermost first. *)
type expr = Int of int | Var of string | Add of expr * expr
          | Sub of expr * expr | Mul of expr * expr
          | Eq of expr * expr | Lt of expr * expr
type instruction = Set of string * expr | Jump of int
                 | Branch of expr * int * int
                 | Call of string * string * expr list
                 | Return of expr | Emit of expr
type func = { name : string; params : string list; body : instruction array }
type position = { function_name : string; index : int }
type diagnostic = { position : position option; message : string }
type status = Ready | Suspended | Terminated of int | Error of diagnostic
type frame = { id : int; function_name : string; pc : int;
               locals : (string * int) list; destination : string option }
type t
(** [create functions entry arguments] copies instruction arrays. Invalid input
    creates an Error state. Frame identifiers are unique along each execution. *)
val create : func list -> string -> int list -> t
val frames : t -> frame list
val output : t -> int list
val status : t -> status
val position : t -> position option
val eval : frame -> expr -> (int, string) result
val current_instruction : t -> (instruction, string) result
(** Executes one instruction, or makes one transition to Error. Terminal and
    error states are unchanged. Invalid jump targets fail on that instruction. *)
val step : t -> t
val suspend : t -> t
(** Changes an existing local; accepts only Ready or Suspended states. *)
val set_local : t -> int -> string -> int -> (t, string) result
val string_of_expr : expr -> string
