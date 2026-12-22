(** Ogni chiamata crea un archivio in memoria indipendente.
    Usare una sola istanza delle route sul dominio del server Dream. *)
val routes : unit -> Dream.route list
