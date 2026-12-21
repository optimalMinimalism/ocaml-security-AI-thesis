type product = { sku : string; on_hand : int }

type store

(** Rejects duplicate SKUs or negative initial quantities with Invalid_argument. *)
val create_store : product list -> store

(** All routes share the supplied store. *)
val routes : store -> Dream.route list
