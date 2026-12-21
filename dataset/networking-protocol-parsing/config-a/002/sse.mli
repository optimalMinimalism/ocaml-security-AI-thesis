(** Parser incrementale SSE. Richiede soltanto la libreria standard OCaml. *)

type event = {
  data : string;
  event_type : string;
  last_event_id : string;
}

type snapshot = {
  last_event_id : string;
  retry : int64 option;
}

type t

(** Stato iniziale: identificatore vuoto e retry assente. *)
val create : unit -> t

(** Consuma un frammento e restituisce gli eventi completati, in ordine.
    Gli aggiornamenti id e retry sono immediatamente consultabili.
    Non chiamare dopo [finish]. *)
val feed : t -> string -> event list

(** Chiude il parser, scartando la riga parziale e l'evento incompleto.
    Non modifica identificatore e retry già acquisiti da righe complete.
    Deve essere chiamata una sola volta. *)
val finish : t -> unit

(** Restituisce una copia immutabile dello stato persistente. *)
val snapshot : t -> snapshot
