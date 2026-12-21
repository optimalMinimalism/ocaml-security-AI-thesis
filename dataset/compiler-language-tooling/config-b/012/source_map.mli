(** Offset e colonne sono misurati in byte; righe e colonne partono da 1. *)

type document = { name : string; content : string }

type fragment =
  | Literal of string
  | Copy of string * int * int

type position = {
  name : string;
  offset : int;
  line : int;
  column : int;
}

type error =
  | Duplicate_document of string
  | Document_not_found of string
  | Invalid_copy_range of { name : string; start : int; stop : int; length : int }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of { name : string; offset : int; length : int }
  | Unmapped of int

type t

(** I documenti sono verificati nell'ordine dato, poi i frammenti nell'ordine
    dato. Gli intervalli Copy sono semiaperti e possono essere vuoti. *)
val build : document list -> fragment list -> (t, error) result

val generated_text : t -> string

(** Gli offset indicano byte esistenti, non posizioni dopo l'ultimo byte. *)
val to_source : t -> int -> (position, error) result

(** Restituisce gli offset generati in ordine crescente, anche se ripetuti
    intervalli sorgente sono stati copiati più volte. *)
val to_generated : t -> string -> int -> (int list, error) result
