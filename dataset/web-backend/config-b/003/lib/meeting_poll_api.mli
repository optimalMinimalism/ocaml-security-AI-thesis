(** Archivio in memoria, da usare nel ciclo eventi Dream di un solo dominio. *)
type store

val create_store : unit -> store
val routes : store -> Dream.route list
