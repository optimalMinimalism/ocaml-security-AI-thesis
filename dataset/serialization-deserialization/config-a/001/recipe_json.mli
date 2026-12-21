type quantity =
  | Amount of { value : float; unit_ : string }
  | Text of string

type ingredient = {
  name : string;
  quantity : quantity;
  alternatives : string list;
  note : string option;
}

type recipe = {
  name : string;
  servings : int;
  ingredients : ingredient list;
  steps : string list;
}

type decode_error = {
  path : string;
  description : string;
}

val to_json : recipe -> Yojson.Safe.t
(** Produce campi in ordine deterministico e omette [note] se vale [None].
    Solleva [Invalid_argument] per quantità numeriche infinite o NaN,
    che non sono numeri JSON. *)

val of_json : Yojson.Safe.t -> (recipe, decode_error) result
(** Ignora i campi aggiuntivi. Tutti i campi previsti, salvo [note], sono
    obbligatori. Una nota presente deve essere una stringa, anche vuota.
    I percorsi hanno forma [$.ingredients[0].quantity.value].
    In presenza di chiavi duplicate viene considerata la prima occorrenza.
    Non impone vincoli di positività a quantità o porzioni. *)
