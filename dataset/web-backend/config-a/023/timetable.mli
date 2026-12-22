(** Carica un nuovo orario e azzera tutti gli stati operativi.
    Da chiamare prima di avviare il server.
    Solleva Invalid_argument per un documento non valido;
    gli errori di lettura del file restano Sys_error. *)
val load : string -> unit

val routes : unit -> Dream.route list
