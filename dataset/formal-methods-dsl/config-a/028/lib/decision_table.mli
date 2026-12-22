(** Analisi esaustiva di tabelle su domini finiti. Nessuna dipendenza esterna. *)
type domain =
  | Boolean of bool list
  | Integer of int list
  | Enumeration of string * string list

 type variable = { name : string; domain : domain }

type value =
  | Bool_value of bool
  | Int_value of int
  | Enum_value of string * string

type expr =
  | Literal of value
  | Variable of string
  | Equal of expr * expr
  | Less of expr * expr
  | And of expr * expr
  | Or of expr * expr
  | Not of expr

type row = { id : string; condition : expr; action : string }
type table = { variables : variable list; rows : row list }
type assignment = (string * value) list

type error = { row_id : string option; message : string }
type checked

(** I domini booleani possono anche essere sottoinsiemi non vuoti di
    [false; true]. L'ordine specificato dei valori viene preservato.
    Occorrenze dello stesso nome di dominio enumerativo devono dichiarare
    esattamente la stessa lista ordinata di etichette. *)
val check : table -> (checked, error list) result

type overlap_kind = Concordant | Discordant
type overlap = {
  first_row : string;
  second_row : string;
  kind : overlap_kind;
  witness : assignment;
}
type unselected_reason = Impossible_condition | Always_preceded
type unselected = { row_id : string; reason : unselected_reason }
type report = {
  assignment_count : int;
  uncovered_count : int;
  uncovered_example : assignment option;
  overlaps : overlap list;
  never_selected : unselected list;
}

(** L'esempio scoperto e ogni testimone sono minimi nell'ordine lessicografico
    definito dalle dichiarazioni. Le coppie seguono l'ordine delle righe.
    Solleva [Invalid_argument] se un conteggio eccede [max_int]. *)
val analyze : checked -> report

type evaluation = No_match | Selected of { row_id : string; action : string }
type assignment_error =
  | Unknown_variable of string
  | Duplicate_binding of string
  | Missing_variable of string
  | Value_outside_domain of string * value

(** L'ordine dei binding in ingresso è libero. L'assegnazione deve contenere
    esattamente una volta ogni variabile, con un valore del suo dominio. *)
val evaluate : checked -> assignment -> (evaluation, assignment_error list) result
