(** Archivio in memoria. Usare nello stesso dominio OCaml del server Dream. *)
type store

val create_store : unit -> store
val routes : store -> Dream.route list
