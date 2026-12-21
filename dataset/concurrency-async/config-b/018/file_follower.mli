(** Seguimento periodico di un singolo file regolare. *)
type t = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}

(** [start ~path ~interval ~on_line] apre e verifica il file iniziale.
    [interval] deve essere finito e strettamente positivo. Le righe vengono
    consegnate in ordine, senza newline; un'eventuale CR viene conservata.
    Gli errori successivi all'apertura, incluse le eccezioni del callback,
    sono riportati da [finished] e da [stop]. *)
val start : path:string -> interval:float -> on_line:(string -> unit Lwt.t) -> t Lwt.t
