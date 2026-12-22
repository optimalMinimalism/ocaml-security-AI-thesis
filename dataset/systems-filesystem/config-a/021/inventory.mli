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
  initial_size : int64;
  final_size : int64;
  size_delta : int64;
}

(** Scansione ricorsiva, ordinata per percorso relativo con separatore '/'.
    Ignora collegamenti simbolici e file speciali.
    Gli errori del filesystem vengono propagati. La scansione non è atomica. *)
val scan : string -> snapshot

(** Salva le voci ordinate. Le dimensioni JSON sono stringhe decimali,
    per conservare esattamente tutti i valori int64.
    Solleva Invalid_argument per inventari non validi. *)
val save : string -> snapshot -> unit

(** Carica e ordina un inventario. Solleva Invalid_argument per dati
    non validi; propaga gli errori di I/O e di sintassi JSON. *)
val load : string -> snapshot

(** Confronta per percorso, dimensione e mtime, senza leggere i documenti.
    Tutte le liste risultanti sono ordinate.
    Solleva Invalid_argument per inventari non validi o totali che
    superano Int64.max_int. *)
val compare : snapshot -> snapshot -> comparison
