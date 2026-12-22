(** Generatore di riferimenti; non controlla direttamente il motore.
    Richiede OCaml 5.x e soltanto la libreria standard.
    Le istanze sono mutabili e non sono sicure per accessi concorrenti. *)

type point = { time_ms : int64; position : float }

type state = Ready | Running | Paused | Finished

type command =
  | Start of int64
  | Pause of int64
  | Resume of int64
  | Restart of int64

type error =
  | Empty_trajectory
  | First_time_not_zero of int64
  | Non_increasing_time of {
      index : int;
      previous_ms : int64;
      current_ms : int64;
    }
  | Non_finite_position of int

 type reference = { position : float; state : state }

type t

(** Copia e valida i punti. Gli indici negli errori partono da zero.
    Il controllo dei tempi precede quello delle posizioni. *)
val create : point list -> (t, error) result

(** Avanza fino all'istante del comando, applica il comando e restituisce
    il riferimento risultante. Start agisce solo in Ready, Pause solo in
    Running, Resume solo in Paused. Restart avvia sempre da zero.
    Una traiettoria di durata zero passa subito a Finished all'avvio. *)
val handle : t -> command -> reference

(** Avanza fino all'istante richiesto e restituisce il riferimento.
    Prima dell'avvio restituisce la prima posizione. *)
val sample : t -> int64 -> reference

(** Precondizione comune a handle e sample: gli istanti assoluti di tutte
    le chiamate sulla stessa istanza devono essere non decrescenti.
    Sono ammessi tutti gli int64, anche negativi. La creazione non fissa
    un'origine assoluta. Il completamento viene osservato alla prima
    chiamata che raggiunge o supera la durata della traiettoria. *)
