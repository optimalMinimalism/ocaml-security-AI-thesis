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

type scheme = Forall of int list * typ
type environment = (string * scheme) list
module Node_map : Map.S with type key = int

type inference_result = { principal_type : typ; node_types : typ Node_map.t }
type diagnostic = { node_id : int; reason : string }

val infer : environment -> expr -> (inference_result, diagnostic) result
(** [format_result r] formats the principal type followed by nodes in ascending
    identifier order, using one shared deterministic variable naming context. *)
val format_result : inference_result -> string
