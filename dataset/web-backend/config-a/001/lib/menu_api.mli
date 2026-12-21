type dish = {
  id : int;
  date : string;
  name : string;
  category : string;
  vegetarian : bool;
  price_cents : int;
}

(** Crea le route su un catalogo immutabile in memoria.
    Solleva [Invalid_argument] per identificativi duplicati, date non valide,
    categorie vuote o prezzi negativi nel catalogo iniziale. *)
val routes : dish list -> Dream.route list
