type product = { sku : string; on_hand : int }
type store

(** Rejects duplicate or empty SKUs and negative quantities with Invalid_argument. *)
val create_store : product list -> store
val routes : store -> Dream.route list
