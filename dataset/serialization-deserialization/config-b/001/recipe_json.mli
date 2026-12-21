type quantity =
  | Amount of { value : float; unit : string }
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

(** Ordine deterministico dei campi. Omette [note] quando vale [None].
    @raise Invalid_argument se una quantità numerica non è finita. *)
val to_json : recipe -> Yojson.Safe.t

(** I percorsi partono da [$], per esempio [$.ingredients[0].quantity.value].
    Ignora i campi sconosciuti. Rifiuta campi previsti duplicati, tipi errati,
    quantità non finite e [note: null]. Non impone vincoli di positività. *)
val of_json : Yojson.Safe.t -> (recipe, decode_error) result
