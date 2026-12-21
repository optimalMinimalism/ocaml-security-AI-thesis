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
val of_json : Yojson.Safe.t -> (recipe, decode_error) result
