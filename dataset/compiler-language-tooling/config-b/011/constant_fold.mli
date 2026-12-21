(** Intervallo sorgente: [start_offset] incluso, [end_offset] escluso. *)
type span = {
  start_offset : int;
  end_offset : int;
}

type expr = {
  span : span;
  node : expr_node;
}

and expr_node =
  | Int of int64
  | Bool of bool
  | Var of string
  | Add of expr * expr
  | Sub of expr * expr
  | Mul of expr * expr
  | Div of expr * expr
  | Eq of expr * expr
  | Lt of expr * expr
  | Not of expr
  | If of expr * expr * expr

type diagnostic = {
  span : span;
  message : string;
}

type result = {
  expr : expr;
  substitutions : int;
  diagnostics : diagnostic list;
}

(** Semplifica l'espressione, visitando solo il ramo selezionato quando
    la condizione di un [If] diventa costante. Le diagnostiche sono
    restituite nell'ordine di visita, da sinistra a destra. *)
val fold : expr -> result
