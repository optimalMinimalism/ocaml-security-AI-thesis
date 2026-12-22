module String_map : Map.S with type key = string
module Int_map : Map.S with type key = int

type expr = { id : int; node : expr_node }
and expr_node =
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
  | TVar of string
  | TArrow of typ * typ
  | TProduct of typ * typ

(** I nomi delle variabili non includono l'apostrofo.
    Le variabili non quantificate sono condivise nell'ambiente per nome. *)
type scheme = { quantified : string list; body : typ }
type environment = scheme String_map.t

type inference_result = {
  principal_type : typ;
  node_types : typ Int_map.t;
}

type diagnostic = { node_id : int; reason : string }

(** Richiede identificatori di nodo univoci. Ogni chiamata ha uno stato
    indipendente. I tipi restituiti condividono una denominazione canonica:
    prima il tipo principale, poi i nodi in ordine crescente di identificatore. *)
val infer : environment -> expr -> (inference_result, diagnostic) result

(** Stampa i nomi gia' assegnati, preservando la loro identita' tra i nodi. *)
val string_of_typ : typ -> string
val string_of_diagnostic : diagnostic -> string
