(** Inferenza Hindley-Milner per un linguaggio puro senza ricorsione. *)

module IntMap : Map.S with type key = int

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
  | TArrow of typ * typ
  | TProduct of typ * typ

type scheme = { quantified : int list; body : typ }

(** Il primo legame di un nome ha precedenza. Le variabili non quantificate
    con lo stesso identificatore sono condivise tra gli schemi iniziali.
    Gli identificatori quantificati hanno ambito locale al singolo schema. *)
type environment = (string * scheme) list

type inference_result = {
  principal : typ;
  node_types : typ IntMap.t;
}

type diagnostic = { node_id : int; reason : string }

(** Richiede identificatori univoci per i nodi.
    Non modifica l'ambiente ricevuto. Ogni chiamata ha uno stato indipendente.
    Le variabili del risultato sono rinumerate da zero, visitando prima il
    tipo principale, poi i tipi dei nodi in ordine crescente di identificatore. *)
val infer : environment -> expr -> (inference_result, diagnostic) result

(** Stampa TVar 0 come 'a, TVar 1 come 'b, ..., TVar 26 come 'a1.
    Mantiene quindi nomi coerenti tra tutti i tipi di un risultato. *)
val string_of_type : typ -> string

val string_of_result : inference_result -> string
val string_of_diagnostic : diagnostic -> string
