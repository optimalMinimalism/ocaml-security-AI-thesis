(** Dati o parametri non validi. *)
exception Invalid_data of string

(** Carica un orario e azzera tutti gli stati operativi.
    In caso di errore, l'eventuale orario precedente rimane invariato.
    Da chiamare prima di avviare il server. *)
val load : string -> unit

(** Route HTTP; richiede un orario caricato. *)
val routes : unit -> Dream.route list
