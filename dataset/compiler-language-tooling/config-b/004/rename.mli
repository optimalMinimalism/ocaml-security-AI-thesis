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

(** [rename tree ~binder_id ~new_name] rinomina un parametro o un let
    non ricorsivo, preservando la risoluzione di tutti i riferimenti.
    Gli identificativi dei nodi devono essere univoci nell'albero.

    Gli identificativi modificati e quelli dei conflitti sono ordinati
    in ordine numerico crescente. Gli identificativi dei nodi restano
    invariati. In caso di rinomina identica viene restituito [tree].

    La selezione viene controllata prima del nome. Un nodo che non
    introduce un legame produce [Selection_absent]. *)
val rename :
  expr -> binder_id:int -> new_name:string ->
  (expr * int list, error) result
