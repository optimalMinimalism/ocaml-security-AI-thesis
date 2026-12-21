(** A quantity is either a number with a unit or a free-form indication. *)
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

(** [path] uses JSONPath-style field and array-index notation, starting at [$]. *)
type decode_error = { path : string; description : string }

(** Encode in a deterministic field order. An absent note is omitted.
    Raises [Invalid_argument] for a non-finite numeric quantity, since JSON
    does not represent NaN or infinity. *)
val to_json : recipe -> Yojson.Safe.t

(** Decode the schema, ignoring additional object fields. Missing required
    fields, duplicate expected fields, and values of the wrong type are errors. *)
val of_json : Yojson.Safe.t -> (recipe, decode_error) result
