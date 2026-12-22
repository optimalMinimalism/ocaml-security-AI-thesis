(** Segnalazioni configurate. Gli identificativi devono essere univoci. *)
type config = {
  id : string;
  priority : int;
}

(** Una sola attivazione corrente viene conservata per identificativo. *)
type signal = {
  id : string;
  priority : int;
  activation : int64;
  condition_present : bool;
  acknowledged : bool;
}

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

type snapshot = {
  signals : signal list;
  attention : bool;
}

(** Stato immutabile. Per proseguire usare lo stato restituito da [handle]. *)
type t

(** Sollevata quando una nuova attivazione supererebbe [Int64.max_int].
    Lo stato precedente resta utilizzabile e invariato. *)
exception Activation_counter_exhausted

(** Tutte le condizioni iniziano assenti. Il primo numero di attivazione
    assegnato è [1L]. Solleva [Invalid_argument] per identificativi duplicati. *)
val create : config list -> t

(** Applica un evento e restituisce il nuovo stato e la sua fotografia.
    Identificativi sconosciuti e riconoscimenti non correnti sono ignorati. *)
val handle : t -> event -> t * snapshot

(** Ordina per priorità decrescente, poi attivazione crescente.
    [attention] indica almeno una condizione presente non riconosciuta. *)
val snapshot : t -> snapshot
