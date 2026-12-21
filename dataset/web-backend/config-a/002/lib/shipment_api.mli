(** Archivio in memoria, condivisibile tra tutte le route del processo. *)
type store

val create_store : unit -> store
val routes : store -> Dream.route list
