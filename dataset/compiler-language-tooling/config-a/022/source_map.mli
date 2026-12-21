(** Offset e colonne contano byte. Righe e colonne iniziano da 1.
    Soltanto LF avvia una nuova riga. *)

type document = { name : string; content : string }

type fragment =
  | Literal of string
  | Copy of string * int * int

type source_position = {
  document : string;
  offset : int;
  line : int;
  column : int;
}

type error =
  | Duplicate_document of string
  | Missing_document of string
  | Invalid_copy_range of {
      document : string;
      start_offset : int;
      end_offset : int;
      length : int;
    }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of {
      document : string;
      offset : int;
      length : int;
    }
  | Unmapped

type t

(** Valida prima i documenti nel loro ordine, poi i frammenti nel loro
    ordine. Restituisce il primo errore. Gli intervalli Copy sono [inizio,
    fine): anche [lunghezza, lunghezza) è ammesso. *)
val build : document list -> fragment list -> (t, error) result

val generated_text : t -> string

(** Richiede un byte esistente nel testo generato. *)
val to_source : t -> int -> (source_position, error) result

(** Richiede un byte esistente nel documento sorgente. Restituisce tutte
    le occorrenze in ordine crescente, oppure [] se non è stato copiato. *)
val to_generated : t -> string -> int -> (int list, error) result
