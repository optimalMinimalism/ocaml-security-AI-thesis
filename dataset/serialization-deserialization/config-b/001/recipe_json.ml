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

let finite value =
  match classify_float value with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let quantity_to_json = function
  | Amount { value; unit } ->
      if not (finite value) then
        invalid_arg "Recipe_json.to_json: quantità numerica non finita";
      `Assoc ["kind", `String "amount"; "value", `Float value;
              "unit", `String unit]
  | Text value ->
      `Assoc ["kind", `String "text"; "value", `String value]

let strings_to_json values =
  `List (List.map (fun value -> `String value) values)

let ingredient_to_json (ingredient : ingredient) =
  let fields = [
    "name", `String ingredient.name;
    "quantity", quantity_to_json ingredient.quantity;
    "alternatives", strings_to_json ingredient.alternatives;
  ] in
  let fields = match ingredient.note with
    | None -> fields
    | Some note -> fields @ ["note", `String note]
  in
  `Assoc fields

let to_json (recipe : recipe) : Yojson.Safe.t =
  `Assoc [
    "name", `String recipe.name;
    "servings", `Int recipe.servings;
    "ingredients", `List (List.map ingredient_to_json recipe.ingredients);
    "steps", strings_to_json recipe.steps;
  ]

let ( let* ) = Result.bind
let error path description = Error { path; description }
let child path field = path ^ "." ^ field

let object_at path = function
  | `Assoc fields -> Ok fields
  | _ -> error path "Atteso un oggetto JSON"

(* Cerca solo il campo richiesto: i campi sconosciuti sono ignorati. *)
let optional_field path fields name =
  let rec loop found = function
    | [] -> Ok found
    | (key, value) :: rest ->
        if key <> name then loop found rest
        else match found with
          | None -> loop (Some value) rest
          | Some _ -> error (child path name) "Campo duplicato"
  in
  loop None fields

let required_field path fields name =
  let* value = optional_field path fields name in
  match value with
  | Some value -> Ok value
  | None -> error (child path name) "Campo obbligatorio assente"

let string_at path = function
  | `String value -> Ok value
  | _ -> error path "Attesa una stringa"

let int_at path = function
  | `Int value -> Ok value
  | `Intlit literal ->
      (match int_of_string_opt literal with
       | Some value -> Ok value
       | None -> error path "Intero fuori dall'intervallo OCaml int")
  | _ -> error path "Atteso un intero JSON"

let number_at path json =
  let checked value =
    if finite value then Ok value
    else error path "Atteso un numero finito rappresentabile come float"
  in
  match json with
  | `Int value -> checked (float_of_int value)
  | `Float value -> checked value
  | `Intlit literal ->
      (match float_of_string_opt literal with
       | Some value -> checked value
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
  | _ -> error path "Attesa una lista JSON"

let field decode path fields name =
  let* json = required_field path fields name in
  decode (child path name) json

let quantity_at path json =
  let* fields = object_at path json in
  let* kind = field string_at path fields "kind" in
  match kind with
  | "amount" ->
      let* value = field number_at path fields "value" in
      let* unit = field string_at path fields "unit" in
      Ok (Amount { value; unit })
  | "text" ->
      let* value = field string_at path fields "value" in
      Ok (Text value)
  | _ -> error (child path "kind") "Valore atteso: amount oppure text"

let ingredient_at path json =
  let* fields = object_at path json in
  let* name = field string_at path fields "name" in
  let* quantity = field quantity_at path fields "quantity" in
  let* alternatives = field (list_at string_at) path fields "alternatives" in
  let* note_json = optional_field path fields "note" in
  let* note = match note_json with
    | None -> Ok None
    | Some json ->
        let* note = string_at (child path "note") json in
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
  Ok { name; servings; ingredients; steps }
