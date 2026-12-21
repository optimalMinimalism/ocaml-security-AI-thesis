(** Hindley–Milner type inference. Node identifiers must be unique. *)

type expr = { id : int; desc : expr_desc }
and expr_desc =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * expr
  | App of expr * expr
  | Pair of expr * expr
  | If of expr * expr * expr
  | Let of string * expr * expr

type typ =
  | TInt
  | TBool
  | TVar of int
  | TFun of typ * typ
  | TPair of typ * typ

(** [Forall (vars, t)] quantifies exactly the listed type variables.
    Other variables are monomorphic and shared across the environment. *)
type scheme = Forall of int list * typ
type environment = (string * scheme) list

module IntMap : Map.S with type key = int

type inference_result = { principal_type : typ; node_types : typ IntMap.t }
type diagnostic = { node_id : int; reason : string }

(** The first environment binding for a name shadows later bindings.
    Output variables are consistently renumbered in first-occurrence order:
    principal type first, then node types by increasing identifier. *)
val infer : environment -> expr -> (inference_result, diagnostic) result

(** Render a canonicalized type. Variable 0 is ['a], 1 is ['b], etc. *)
val string_of_type : typ -> string
