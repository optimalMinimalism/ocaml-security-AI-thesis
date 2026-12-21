(** Elenco delle segnalazioni e riconoscimento delle singole attivazioni. *)

type config = { id : string; priority : int }

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

type annunciation = {
  id : string;
  priority : int;
  activation : int64;
  condition_present : bool;
  acknowledged : bool;
}

type output = { annunciations : annunciation list; attention : bool }

type t

(** [create configs] inizializza tutte le condizioni come assenti.
    Solleva [Invalid_argument] se un identificativo compare più volte. *)
val create : config list -> t

(** Restituisce lo stato corrente, senza modificarlo. *)
val snapshot : t -> output

(** Applica un evento e restituisce lo stato risultante.
    Solleva [Failure] senza modificare lo stato se una nuova attivazione
    richiederebbe un numero maggiore di [Int64.max_int]. *)
val handle : t -> event -> output
