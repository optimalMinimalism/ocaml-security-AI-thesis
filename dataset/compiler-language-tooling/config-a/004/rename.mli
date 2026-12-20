type expr = { id : int; node : node }
and node =
  | Int of int
  | Var of string
  | Add of expr * expr
  | Fun of string * expr
  | Apply of expr * expr
  | Let of string * expr * expr

type error =
  | Selection_absent
  | Invalid_name of string
  | Scope_conflict of int list

(** Gli identificativi dei nodi devono essere univoci nell'intero albero.
    Gli identificativi restituiti sono ordinati in ordine crescente.
    La selezione viene verificata prima della validita del nuovo nome. *)
val rename :
  expr -> binder_id:int -> new_name:string ->
  (expr * int list, error) result
