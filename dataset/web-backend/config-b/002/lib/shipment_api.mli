(** Archivio in memoria, da usare nel ciclo di eventi Dream del processo. *)
type store

val create_store : unit -> store
val routes : store -> Dream.route list
