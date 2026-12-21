(** Offset e colonne contano byte; righe e colonne partono da 1.
    Soltanto LF avvia una nuova riga. *)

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
  | Missing_document of string
  | Invalid_copy_range of {
      name : string;
      start_offset : int;
      end_offset : int;
      length : int;
    }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of {
      name : string;
      offset : int;
      length : int;
    }
  | Unmapped of int

type t

(** Valida prima i documenti nell'ordine dato, poi i frammenti nel loro
    ordine. Gli intervalli Copy sono semiaperti; quelli vuoti sono ammessi,
    anche alla fine del documento. Restituisce il primo errore. *)
val build : (string * string) list -> fragment list -> (t, error) result

val generated_text : t -> string

(** La query deve indicare un byte esistente del testo generato. *)
val to_source : t -> int -> (position, error) result

(** La query deve indicare un byte esistente del documento.
    Un documento sconosciuto produce Missing_document prima di validare
    l'offset. Il risultato contiene tutte le occorrenze in ordine crescente;
    una posizione valida mai copiata produce Ok []. *)
val to_generated : t -> string -> int -> (int list, error) result
