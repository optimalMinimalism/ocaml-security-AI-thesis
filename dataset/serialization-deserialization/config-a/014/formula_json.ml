type operator = Add | Subtract | Multiply | Divide

type expr =
  | Number of float
  | Cell of string
  | Binary of operator * expr * expr
  | Call of string * expr list

type error = { path : string; message : string }

let ( let* ) = Result.bind
let fail path message = Error { path; message }
let field_path path name = path ^ "." ^ name
let index_path path index = path ^ "[" ^ string_of_int index ^ "]"
let is_letter c = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
let is_digit c = c >= '0' && c <= '9'

let valid_name s =
  String.length s > 0 && String.for_all is_letter s

let valid_address s =
  let length = String.length s in
  let rec letters i =
    if i < length && is_letter s.[i] then letters (i + 1) else i
  in
  let rec digits i =
    i = length || (is_digit s.[i] && digits (i + 1))
  in
  let i = letters 0 in
  i > 0 && i < length && s.[i] >= '1' && s.[i] <= '9'
  && digits (i + 1)

let finite f = match classify_float f with FP_nan | FP_infinite -> false | _ -> true

let get_field path fields name =
  match List.assoc_opt name fields with
  | Some value -> Ok value
  | None -> fail (field_path path name) "Campo obbligatorio mancante"

let get_string path = function
  | `String s -> Ok s
  | _ -> fail path "È richiesta una stringa"

let operator_of_string path = function
  | "+" -> Ok Add
  | "-" -> Ok Subtract
  | "*" -> Ok Multiply
  | "/" -> Ok Divide
  | _ -> fail path "Operatore non valido"

let string_of_operator = function
  | Add -> "+" | Subtract -> "-" | Multiply -> "*" | Divide -> "/"

let rec of_json path json =
  match json with
  | `Assoc fields ->
      let* kind_value = get_field path fields "kind" in
      let* kind = get_string (field_path path "kind") kind_value in
      (match kind with
       | "number" ->
           let value_path = field_path path "value" in
           let* value = get_field path fields "value" in
           let* number = match value with
             | `Int n -> Ok (float_of_int n)
             | `Float f -> Ok f
             | _ -> fail value_path "È richiesto un numero"
           in
           if finite number then Ok (Number number)
           else fail value_path "Il numero deve essere finito"
       | "cell" ->
           let address_path = field_path path "address" in
           let* value = get_field path fields "address" in
           let* address = get_string address_path value in
           if valid_address address then Ok (Cell (String.uppercase_ascii address))
           else fail address_path "Indirizzo di cella non valido"
       | "binary" ->
           let op_path = field_path path "op" in
           let* value = get_field path fields "op" in
           let* op_string = get_string op_path value in
           let* op = operator_of_string op_path op_string in
           let* left_json = get_field path fields "left" in
           let* left = of_json (field_path path "left") left_json in
           let* right_json = get_field path fields "right" in
           let* right = of_json (field_path path "right") right_json in
           Ok (Binary (op, left, right))
       | "call" ->
           let name_path = field_path path "name" in
           let* value = get_field path fields "name" in
           let* name = get_string name_path value in
           if not (valid_name name) then fail name_path "Nome di funzione non valido"
           else
             let args_path = field_path path "args" in
             let* args_json = get_field path fields "args" in
             let* args = match args_json with
               | `List values -> of_json_list args_path 0 values
               | _ -> fail args_path "È richiesto un array"
             in
             Ok (Call (String.uppercase_ascii name, args))
       | _ -> fail (field_path path "kind") "Tipo di espressione non valido")
  | _ -> fail path "È richiesto un oggetto"

and of_json_list path index = function
  | [] -> Ok []
  | value :: rest ->
      let* first = of_json (index_path path index) value in
      let* remaining = of_json_list path (index + 1) rest in
      Ok (first :: remaining)

let decode input =
  try of_json "$" (Yojson.Basic.from_string input) with
  | Yojson.Json_error message -> fail "$" ("JSON non valido: " ^ message)

let rec to_json path = function
  | Number value ->
      if finite value then Ok (`Assoc [("kind", `String "number"); ("value", `Float value)])
      else fail (field_path path "value") "Il numero deve essere finito"
  | Cell address ->
      if valid_address address then
        Ok (`Assoc [("kind", `String "cell"); ("address", `String (String.uppercase_ascii address))])
      else fail (field_path path "address") "Indirizzo di cella non valido"
  | Binary (op, left, right) ->
      let* left_json = to_json (field_path path "left") left in
      let* right_json = to_json (field_path path "right") right in
      Ok (`Assoc [("kind", `String "binary"); ("op", `String (string_of_operator op));
                  ("left", left_json); ("right", right_json)])
  | Call (name, args) ->
      if not (valid_name name) then fail (field_path path "name") "Nome di funzione non valido"
      else
        let* args_json = to_json_list (field_path path "args") 0 args in
        Ok (`Assoc [("kind", `String "call"); ("name", `String (String.uppercase_ascii name));
                    ("args", `List args_json)])

and to_json_list path index = function
  | [] -> Ok []
  | expr :: rest ->
      let* first = to_json (index_path path index) expr in
      let* remaining = to_json_list path (index + 1) rest in
      Ok (first :: remaining)

let encode expr =
  let* json = to_json "$" expr in
  Ok (Yojson.Basic.to_string json)
