(** Generatore di riferimenti; non controlla il motore.

    Per ogni istanza, gli istanti assoluti passati a [handle] e [sample]
    devono essere globalmente non decrescenti. Possono essere negativi.
    L'istanza è mutabile e richiede accesso sequenziale. *)

type point = {
  time_ms : int64;
  position : float;
}

type command =
  | Start of int64
  | Pause of int64
  | Resume of int64
  | Restart of int64

type state = Ready | Running | Paused | Finished

type error =
  | Empty_trajectory
  | First_time_not_zero of int64
  | Non_increasing_time of {
      index : int;
      previous_ms : int64;
      current_ms : int64;
    }
  | Non_finite_position of int

(** Gli indici negli errori partono da zero. *)
type sample = {
  position : float;
  state : state;
}

type t

val create : point list -> (t, error) result
(** Accetta tempi strettamente crescenti, con primo tempo zero,
    e posizioni finite. L'istanza nasce in [Ready]. *)

val handle : t -> command -> unit
(** Aggiorna prima l'esecuzione all'istante del comando.
    [Start] agisce solo in [Ready], [Pause] solo in [Running],
    [Resume] solo in [Paused]. [Restart] riparte sempre da zero.
    Gli altri comandi non hanno effetti ulteriori.
    Avviare una traiettoria di un punto produce subito [Finished]. *)

val sample : t -> at:int64 -> sample
(** Aggiorna l'esecuzione e restituisce il riferimento.
    In [Ready] restituisce la prima posizione; in [Paused] la posizione
    congelata; in [Finished] l'ultima posizione. *)
