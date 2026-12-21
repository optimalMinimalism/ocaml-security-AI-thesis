(** Parser incrementale SSE. Richiede OCaml 5.x e solo la libreria standard.
    I frammenti devono essere già UTF-8 e senza BOM iniziale.
    Ogni istanza va utilizzata sequenzialmente. *)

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

val create : unit -> t
(** Crea un parser con identificatore vuoto e retry assente. *)

val feed : t -> string -> event list
(** Consuma un frammento e restituisce gli eventi completati, in ordine.
    Una CR termina subito la riga; un eventuale LF successivo è assorbito,
    anche se arriva in un altro frammento.
    Solleva [Invalid_argument] se il parser è già stato chiuso. *)

val finish : t -> unit
(** Chiude il parser senza emettere eventi. Interpreta l'eventuale ultima
    riga senza separatore, conservandone gli aggiornamenti id/retry, poi
    scarta l'evento pendente. Va chiamata una sola volta e non deve essere
    seguita da altre chiamate a [feed]. *)

val snapshot : t -> snapshot
(** Restituisce una copia immutabile dello stato corrente, anche dopo
    [finish]. *)
