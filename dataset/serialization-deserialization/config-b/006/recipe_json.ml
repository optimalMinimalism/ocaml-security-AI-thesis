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

type decode_error = { path : string; description : string }

let quantity_to_json = function
  | Amount { value; unit_ } ->
      (match classify_float value with
       | FP_nan | FP_infinite -> invalid_arg "Recipe_json.to_json: non-finite quantity"
       | FP_normal | FP_subnormal | FP_zero -> ());
      `Assoc [ ("kind", `String "amount"); ("value", `Float value); ("unit", `String unit_) ]
  | Text value ->
      `Assoc [ ("kind", `String "text"); ("value", `String value) ]

let ingredient_to_json (ingredient : ingredient) =
  let fields =
    [ ("name", `String ingredient.name);
      ("quantity", quantity_to_json ingredient.quantity);
      ("alternatives", `List (List.map (fun s -> `String s) ingredient.alternatives)) ]
  in
  let fields = match ingredient.note with None -> fields | Some s -> fields @ [ ("note", `String s) ] in
  `Assoc fields

let to_json (recipe : recipe) =
  `Assoc
    [ ("name", `String recipe.name);
      ("servings", `Int recipe.servings);
      ("ingredients", `List (List.map ingredient_to_json recipe.ingredients));
      ("steps", `List (List.map (fun s -> `String s) recipe.steps)) ]

let error path description = Error { path; description }
let ( let* ) = Result.bind
let field_path path name = path ^ "." ^ name

let object_at path = function
  | `Assoc fields -> Ok fields
  | _ -> error path "expected an object"

let lookup path fields name =
  let matches = List.filter_map (fun (key, value) -> if key = name then Some value else None) fields in
  match matches with
  | [] -> Ok None
  | [value] -> Ok (Some value)
  | _ -> error (field_path path name) "duplicate field"

let required path fields name =
  let* value = lookup path fields name in
  match value with
  | Some value -> Ok value
  | None -> error (field_path path name) "missing required field"

let string_at path = function
  | `String value -> Ok value
  | _ -> error path "expected a string"

let int_at path = function
  | `Int value -> Ok value
  | `Intlit value ->
      (match int_of_string_opt value with
       | Some n -> Ok n
       | None -> error path "integer is outside the supported range")
  | _ -> error path "expected an integer"

let number_at path = function
  | `Int value -> Ok (float_of_int value)
  | (`Intlit text as json) ->
      (match json with
       | `Intlit _ ->
           (match float_of_string_opt text with
            | Some n when Float.is_finite n -> Ok n
            | _ -> error path "number is outside the supported range")
       | _ -> assert false)
  | `Float value when Float.is_finite value -> Ok value
  | `Float _ -> error path "expected a finite number"
  | _ -> error path "expected a number"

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
  | _ -> error path "expected an array"

let decode_quantity path json =
  let* fields = object_at path json in
  let* kind_json = required path fields "kind" in
  let* kind = string_at (field_path path "kind") kind_json in
  match kind with
  | "amount" ->
      let* value_json = required path fields "value" in
      let* value = number_at (field_path path "value") value_json in
      let* unit_json = required path fields "unit" in
      let* unit_ = string_at (field_path path "unit") unit_json in
      Ok (Amount { value; unit_ })
  | "text" ->
      let* value_json = required path fields "value" in
      let* value = string_at (field_path path "value") value_json in
      Ok (Text value)
  | _ -> error (field_path path "kind") "expected 'amount' or 'text'"

let decode_ingredient path json =
  let* fields = object_at path json in
  let* name_json = required path fields "name" in
  let* name = string_at (field_path path "name") name_json in
  let* quantity_json = required path fields "quantity" in
  let* quantity = decode_quantity (field_path path "quantity") quantity_json in
  let* alternatives_json = required path fields "alternatives" in
  let* alternatives = list_at string_at (field_path path "alternatives") alternatives_json in
  let* note_json = lookup path fields "note" in
  let* note = match note_json with
    | None -> Ok None
    | Some json -> let* value = string_at (field_path path "note") json in Ok (Some value)
  in
  Ok ({ name; quantity; alternatives; note } : ingredient)

let of_json json =
  let path = "$" in
  let* fields = object_at path json in
  let* name_json = required path fields "name" in
  let* name = string_at (field_path path "name") name_json in
  let* servings_json = required path fields "servings" in
  let* servings = int_at (field_path path "servings") servings_json in
  let* ingredients_json = required path fields "ingredients" in
  let* ingredients = list_at decode_ingredient (field_path path "ingredients") ingredients_json in
  let* steps_json = required path fields "steps" in
  let* steps = list_at string_at (field_path path "steps") steps_json in
  Ok ({ name; servings; ingredients; steps } : recipe)
