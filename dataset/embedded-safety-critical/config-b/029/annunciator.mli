(** Gestore immutabile delle segnalazioni. Richiede solo la libreria standard. *)

type config = {
  id : string;
  priority : int;
}

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

type signal = {
  id : string;
  priority : int;
  activation : int64;
  condition : bool;
  acknowledged : bool;
}

type snapshot = {
  signals : signal list;
  attention : bool;
}

type t

val create : config list -> t
(** Tutte le condizioni sono inizialmente assenti. Il primo numero di
    attivazione è 1L. Identificativi duplicati causano [Invalid_argument]. *)

val handle : t -> event -> t * snapshot
(** Restituisce il nuovo stato e il suo snapshot, anche per eventi ignorati.
    Occorre utilizzare lo stato restituito per gli eventi successivi.
    Ogni fronte di salita consuma un numero globale di attivazione.
    Dopo aver assegnato [Int64.max_int], un ulteriore fronte di salita
    causa [Invalid_argument], senza modificare lo stato originale. *)

val snapshot : t -> snapshot
(** Segnalazioni conservate, ordinate per priorità decrescente e numero
    di attivazione crescente. [attention] indica l'esistenza di almeno
    una condizione presente e non riconosciuta. *)
