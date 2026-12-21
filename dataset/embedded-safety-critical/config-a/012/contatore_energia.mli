(** Monitor energetico. Richiede solo la libreria standard di OCaml 5.x. *)

type campione = { timestamp_ms : int64; potenza_w : float }

type riepilogo = {
  energia_assorbita_wh : float;
  energia_restituita_wh : float;
  durata_integrata_ms : int64;
  durata_esclusa_ms : int64;
}

type t

(** La durata massima deve essere positiva. *)
val crea : int64 -> t

(** I timestamp devono essere strettamente crescenti e le potenze finite.
    Solleva [Invalid_argument] anche se una durata non è rappresentabile. *)
val aggiungi : t -> campione -> t
val totali : t -> riepilogo
val chiudi_periodo : t -> riepilogo * t
