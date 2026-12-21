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

let ( let* ) = Result.bind

let error path description = Error { path; description }
let field_path path key = path ^ "." ^ key

let object_at path = function
  | `Assoc fields -> Ok fields
  | _ -> error path "Atteso un oggetto JSON"

let required path fields key =
  match List.assoc_opt key fields with
  | Some value -> Ok value
  | None -> error (field_path path key) "Campo obbligatorio assente"

let string_at path = function
  | `String value -> Ok value
  | _ -> error path "Attesa una stringa"

let int_at path = function
  | `Int value -> Ok value
  | `Intlit value ->
      (match int_of_string_opt value with
       | Some value -> Ok value
       | None -> error path "Intero fuori dall'intervallo rappresentabile")
  | _ -> error path "Atteso un intero JSON"

let finite_at path value =
  if Float.is_finite value then Ok value
  else error path "Atteso un numero finito rappresentabile come float"

let number_at path = function
  | `Int value -> finite_at path (float_of_int value)
  | `Float value -> finite_at path value
  | `Intlit value ->
      (match float_of_string_opt value with
       | Some value -> finite_at path value
       | None -> error path "Numero non rappresentabile come float")
  | _ -> error path "Atteso un numero JSON"

let list_at decode path = function
  | `List values ->
      let rec loop index acc = function
        | [] -> Ok (List.rev acc)
        | value :: rest ->
            let item_path = Printf.sprintf "%s[%d]" path index in
            let* item = decode item_path value in
            loop (index + 1) (item :: acc) rest
      in
      loop 0 [] values
  | _ -> error path "Atteso un array JSON"

let field decode path fields key =
  let* value = required path fields key in
  decode (field_path path key) value

let quantity_at path json =
  let* fields = object_at path json in
  let* kind = field string_at path fields "kind" in
  match kind with
  | "amount" ->
      let* value = field number_at path fields "value" in
      let* unit_ = field string_at path fields "unit" in
      Ok (Amount { value; unit_ })
  | "text" ->
      let* value = field string_at path fields "value" in
      Ok (Text value)
  | _ ->
      error (field_path path "kind")
        "Tipo di quantità sconosciuto: atteso 'amount' oppure 'text'"

let ingredient_at path json =
  let* fields = object_at path json in
  let* name = field string_at path fields "name" in
  let* quantity = field quantity_at path fields "quantity" in
  let* alternatives = field (list_at string_at) path fields "alternatives" in
  let* note =
    match List.assoc_opt "note" fields with
    | None -> Ok None
    | Some value ->
        let* note = string_at (field_path path "note") value in
        Ok (Some note)
  in
  Ok ({ name; quantity; alternatives; note } : ingredient)

let of_json (json : Yojson.Safe.t) : (recipe, decode_error) result =
  let path = "$" in
  let* fields = object_at path json in
  let* name = field string_at path fields "name" in
  let* servings = field int_at path fields "servings" in
  let* ingredients = field (list_at ingredient_at) path fields "ingredients" in
  let* steps = field (list_at string_at) path fields "steps" in
  Ok ({ name; servings; ingredients; steps } : recipe)

let string_list_to_json values =
  `List (List.map (fun value -> `String value) values)

let quantity_to_json = function
  | Amount { value; unit_ } ->
      if not (Float.is_finite value) then
        invalid_arg "Recipe_json.to_json: quantità numerica non finita";
      `Assoc [
        "kind", `String "amount";
        "value", `Float value;
        "unit", `String unit_;
      ]
  | Text value ->
      `Assoc [
        "kind", `String "text";
        "value", `String value;
      ]

let ingredient_to_json (ingredient : ingredient) =
  let fields = [
    "name", `String ingredient.name;
    "quantity", quantity_to_json ingredient.quantity;
    "alternatives", string_list_to_json ingredient.alternatives;
  ] in
  let fields =
    match ingredient.note with
    | None -> fields
    | Some note -> fields @ ["note", `String note]
  in
  `Assoc fields

let to_json (recipe : recipe) : Yojson.Safe.t =
  `Assoc [
    "name", `String recipe.name;
    "servings", `Int recipe.servings;
    "ingredients", `List (List.map ingredient_to_json recipe.ingredients);
    "steps", string_list_to_json recipe.steps;
  ]
