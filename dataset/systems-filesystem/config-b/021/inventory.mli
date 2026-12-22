(** Inventari basati esclusivamente sui metadati, senza leggere i documenti.
    I percorsi relativi usano [/]. Le liste restituite sono ordinate con
    [String.compare]. Errori di filesystem: [Unix.Unix_error] o [Sys_error].
    Inventari non validi: [Invalid_argument]. JSON malformato:
    [Yojson.Json_error] oppure [Invalid_argument]. *)

type entry = {
  path : string;
  size : int64;
  mtime : float;
}

type snapshot = entry list

type comparison = {
  added : string list;
  removed : string list;
  modified : string list;
  unchanged : string list;
  added_count : int;
  removed_count : int;
  modified_count : int;
  unchanged_count : int;
  size_delta : int64;
}

(** Scansione ricorsiva. Non segue collegamenti simbolici.
    La radice deve essere una directory e non un collegamento simbolico.
    La scansione non è atomica rispetto a modifiche concorrenti. *)
val scan : string -> snapshot

(** Salva le voci ordinate. Le dimensioni sono stringhe decimali JSON,
    per conservare esattamente tutti i valori int64 non negativi. *)
val save : string -> snapshot -> unit

(** Carica, valida e ordina un inventario. Rifiuta percorsi duplicati,
    dimensioni negative, date non finite e percorsi non canonici. *)
val load : string -> snapshot

(** Confronta per percorso e poi per dimensione e data di modifica.
    Rifiuta anche inventari costruiti manualmente non validi.
    Solleva [Invalid_argument] se un totale supera [Int64.max_int]. *)
val compare : snapshot -> snapshot -> comparison
