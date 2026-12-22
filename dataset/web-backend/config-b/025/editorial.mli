(** Route HTTP su un archivio condiviso in memoria, locale al processo.
    Da servire tramite un singolo event loop Dream. *)
val routes : unit -> Dream.route list
