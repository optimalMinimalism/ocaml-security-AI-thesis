(** Tabelle decisionali su domini finiti. Nessuna dipendenza esterna. *)

type enum_domain = { name : string; labels : string list }

type domain =
  | Boolean
  | Integer of int list
  | Enumeration of string

type variable = { name : string; domain : domain }

type expr =
  | Bool of bool
  | Int of int
  | Label of string * string
  | Var of string
  | Eq of expr * expr
  | Lt of expr * expr
  | And of expr * expr
  | Or of expr * expr
  | Not of expr

type row = { id : string; condition : expr; action : string }

type table = {
  enums : enum_domain list;
  variables : variable list;
  rows : row list;
}

type error_kind = Declaration | Typing

type check_error = {
  kind : error_kind;
  row_id : string option;
  message : string;
}

(** Un valore enumerativo include sempre il nome del dominio. *)
type value =
  | Boolean_value of bool
  | Integer_value of int
  | Enum_value of string * string

type assignment = (string * value) list

(** Tabella controllata e compilata, immutabile dall'esterno. *)
type checked

type check_result = (checked, check_error list) result
val check : table -> check_result

type coverage = {
  uncovered_count : int;
  minimum_uncovered : assignment option;
}

type overlap_kind = Concordant | Discordant

type overlap = {
  first_row : string;
  second_row : string;
  kind : overlap_kind;
  witness : assignment;
}

type never_reason = Impossible_condition | Always_preceded

type never_selected = { row_id : string; reason : never_reason }

type row_statistics = {
  row_id : string;
  applicable_count : int;
  selected_count : int;
}

type analysis_result = {
  assignment_count : int;
  coverage : coverage;
  overlaps : overlap list;
  never_selected : never_selected list;
  statistics : row_statistics list;
}

(** Enumera l'intero prodotto cartesiano. L'ordine e' quello delle
    dichiarazioni e dei valori; per Boolean, false precede true.
    Gli esempi e i testimoni sono le prime assegnazioni in tale ordine.
    Le coppie di righe sono ordinate per indice di dichiarazione.
    Il prodotto dei domini deve essere rappresentabile da un int OCaml;
    altrimenti viene sollevata Invalid_argument prima dell'enumerazione. *)
val analyze : checked -> analysis_result

type assignment_error =
  | Unknown_variable of string
  | Duplicate_binding of string
  | Missing_variable of string
  | Invalid_value of string * value

type selection =
  | Selected of { row_id : string; action : string }
  | No_match

type evaluation_result = (selection, assignment_error list) result

(** Accetta i binding in qualsiasi ordine, ma richiede esattamente un
    valore appartenente al dominio di ciascuna variabile dichiarata.
    Tutti i binding sono controllati prima di valutare le condizioni. *)
val evaluate : checked -> assignment -> evaluation_result
