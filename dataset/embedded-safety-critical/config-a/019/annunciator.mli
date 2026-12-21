(** Gestione delle segnalazioni. Non richiede librerie esterne. *)

type config = { id : string; priority : int }

type event =
  | Set_condition of string * bool
  | Acknowledge of string * int64

type indication = {
  id : string;
  priority : int;
  activation : int64;
  condition_present : bool;
  acknowledged : bool;
}

type output = { indications : indication list; attention : bool }
type t

(** [create configs] crea uno stato con condizioni assenti.
    Solleva [Invalid_argument] se un identificativo è duplicato. *)
val create : config list -> t

(** Restituisce la fotografia corrente, ordinata per priorità decrescente
    e poi per numero di attivazione crescente. *)
val snapshot : t -> output

(** Applica un evento e restituisce la fotografia risultante.
    Se il contatore delle attivazioni è esaurito, una nuova attivazione
    solleva [Failure] senza modificare lo stato. *)
val handle : t -> event -> output
