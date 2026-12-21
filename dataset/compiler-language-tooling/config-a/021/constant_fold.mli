(** Intervallo sorgente [start_offset, end_offset). *)
type span = {
  start_offset : int;
  end_offset : int;
}

type expr = {
  span : span;
  desc : expr_desc;
}
and expr_desc =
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
  ast : expr;
  substitutions : int;
  diagnostics : diagnostic list;
}

(** Semplifica un AST già correttamente tipizzato.
    Gli operandi vengono visitati da sinistra a destra.
    Ogni sostituzione conserva l'intervallo del nodo sostituito.
    Una divisione con divisore costante zero produce una diagnostica
    sull'intervallo della divisione, anche se il dividendo non è costante.
    I rami non selezionati di un condizionale costante non vengono visitati. *)
val fold : expr -> result
