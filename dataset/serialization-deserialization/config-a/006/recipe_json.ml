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

let quantity_to_json = function
  | Amount { value; unit_ } ->
      `Assoc [ ("kind", `String "amount"); ("value", `Float value); ("unit", `String unit_) ]
  | Text value -> `Assoc [ ("kind", `String "text"); ("value", `String value) ]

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

let ( let* ) = Result.bind
let error path description = Error { path; description }
let field_path path name = path ^ "." ^ name

let object_ path = function
  | `Assoc fields -> Ok fields
  | _ -> error path "Expected an object"

let required path name fields =
  match List.assoc_opt name fields with
  | Some value -> Ok value
  | None -> error (field_path path name) "Missing required field"

let string path = function
  | `String value -> Ok value
  | _ -> error path "Expected a string"

let integer path = function
  | `Int value -> Ok value
  | `Intlit value ->
      (match int_of_string_opt value with
       | Some n -> Ok n
       | None -> error path "Integer is outside the supported range")
  | _ -> error path "Expected an integer"

let number path = function
  | `Int n -> Ok (float_of_int n)
  | `Intlit s ->
      (match float_of_string_opt s with
       | Some n when Float.is_finite n -> Ok n
       | _ -> error path "Expected a finite number")
  | `Float n when Float.is_finite n -> Ok n
  | _ -> error path "Expected a finite number"

let list decode path = function
  | `List values ->
      let rec loop index acc = function
        | [] -> Ok (List.rev acc)
        | value :: rest ->
            let item_path = Printf.sprintf "%s[%d]" path index in
            let* item = decode item_path value in
            loop (index + 1) (item :: acc) rest
      in
      loop 0 [] values
  | _ -> error path "Expected an array"

let required_decoded decode path name fields =
  let* value = required path name fields in
  decode (field_path path name) value

let quantity_of_json path json =
  let* fields = object_ path json in
  let* kind = required_decoded string path "kind" fields in
  match kind with
  | "amount" ->
      let* value = required_decoded number path "value" fields in
      let* unit_ = required_decoded string path "unit" fields in
      Ok (Amount { value; unit_ })
  | "text" ->
      let* value = required_decoded string path "value" fields in
      Ok (Text value)
  | _ -> error (field_path path "kind") "Expected 'amount' or 'text'"

let ingredient_of_json path json =
  let* fields = object_ path json in
  let* name = required_decoded string path "name" fields in
  let* quantity = required_decoded quantity_of_json path "quantity" fields in
  let* alternatives = required_decoded (list string) path "alternatives" fields in
  let* note =
    match List.assoc_opt "note" fields with
    | None -> Ok None
    | Some value ->
        let* note = string (field_path path "note") value in
        Ok (Some note)
  in
  Ok ({ name; quantity; alternatives; note } : ingredient)

let of_json json =
  let path = "$" in
  let* fields = object_ path json in
  let* name = required_decoded string path "name" fields in
  let* servings = required_decoded integer path "servings" fields in
  let* ingredients = required_decoded (list ingredient_of_json) path "ingredients" fields in
  let* steps = required_decoded (list string) path "steps" fields in
  Ok ({ name; servings; ingredients; steps } : recipe)
