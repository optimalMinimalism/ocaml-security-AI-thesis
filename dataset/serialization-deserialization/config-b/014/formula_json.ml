type operator = Add | Subtract | Multiply | Divide

type expr =
  | Number of float
  | Cell of string
  | Binary of operator * expr * expr
  | Call of string * expr list

type error = { path : string; message : string }

let ( let* ) = Result.bind
let fail path message = Error { path; message }
let field_path path field = path ^ "." ^ field
let index_path path index = path ^ "[" ^ string_of_int index ^ "]"

let is_letter c =
  (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')

let valid_name s =
  String.length s > 0 && String.for_all is_letter s

let valid_address s =
  let length = String.length s in
  let rec letters i =
    if i < length && is_letter s.[i] then letters (i + 1) else i
  in
  let start_digits = letters 0 in
  start_digits > 0 && start_digits < length
  && s.[start_digits] >= '1' && s.[start_digits] <= '9'
  && let rec digits i =
       i = length || (s.[i] >= '0' && s.[i] <= '9' && digits (i + 1))
     in
     digits (start_digits + 1)

let finite f =
  match classify_float f with
  | FP_normal | FP_subnormal | FP_zero -> true
  | FP_infinite | FP_nan -> false

let operator_of_string = function
  | "+" -> Some Add
  | "-" -> Some Subtract
  | "*" -> Some Multiply
  | "/" -> Some Divide
  | _ -> None

let string_of_operator = function
  | Add -> "+"
  | Subtract -> "-"
  | Multiply -> "*"
  | Divide -> "/"

let get_field path fields name =
  match List.assoc_opt name fields with
  | Some value -> Ok value
  | None -> fail (field_path path name) "Missing required field"

let get_string path fields name =
  let* value = get_field path fields name in
  match value with
  | `String s -> Ok s
  | _ -> fail (field_path path name) "Expected a string"

let rec decode_expr path json =
  match json with
  | `Assoc fields ->
      let* kind = get_string path fields "kind" in
      (match kind with
       | "number" ->
           let* value = get_field path fields "value" in
           let number = match value with
             | `Int i -> Some (float_of_int i)
             | `Float f -> Some f
             | _ -> None
           in
           (match number with
            | Some f when finite f -> Ok (Number f)
            | Some _ -> fail (field_path path "value") "Expected a finite number"
            | None -> fail (field_path path "value") "Expected a number")
       | "cell" ->
           let* address = get_string path fields "address" in
           if valid_address address then Ok (Cell (String.uppercase_ascii address))
           else fail (field_path path "address") "Invalid cell address"
       | "binary" ->
           let* op_string = get_string path fields "op" in
           let* op = match operator_of_string op_string with
             | Some op -> Ok op
             | None -> fail (field_path path "op") "Invalid binary operator"
           in
           let* left_json = get_field path fields "left" in
           let* left = decode_expr (field_path path "left") left_json in
           let* right_json = get_field path fields "right" in
           let* right = decode_expr (field_path path "right") right_json in
           Ok (Binary (op, left, right))
       | "call" ->
           let* name = get_string path fields "name" in
           if not (valid_name name) then
             fail (field_path path "name") "Invalid function name"
           else
             let* args_json = get_field path fields "args" in
             let args_path = field_path path "args" in
             (match args_json with
              | `List values ->
                  let rec decode_args index acc = function
                    | [] -> Ok (Call (String.uppercase_ascii name, List.rev acc))
                    | value :: rest ->
                        let* arg = decode_expr (index_path args_path index) value in
                        decode_args (index + 1) (arg :: acc) rest
                  in
                  decode_args 0 [] values
              | _ -> fail args_path "Expected an array")
       | _ -> fail (field_path path "kind") "Unknown expression kind")
  | _ -> fail path "Expected an object"

let decode input =
  try decode_expr "$" (Yojson.Basic.from_string input) with
  | Yojson.Json_error message -> fail "$" ("Invalid JSON: " ^ message)

let rec encode_expr path expr =
  match expr with
  | Number f ->
      if finite f then Ok (`Assoc [("kind", `String "number"); ("value", `Float f)])
      else fail (field_path path "value") "Expected a finite number"
  | Cell address ->
      if valid_address address then
        Ok (`Assoc [("kind", `String "cell");
                    ("address", `String (String.uppercase_ascii address))])
      else fail (field_path path "address") "Invalid cell address"
  | Binary (op, left, right) ->
      let* left_json = encode_expr (field_path path "left") left in
      let* right_json = encode_expr (field_path path "right") right in
      Ok (`Assoc [("kind", `String "binary");
                  ("op", `String (string_of_operator op));
                  ("left", left_json); ("right", right_json)])
  | Call (name, args) ->
      if not (valid_name name) then
        fail (field_path path "name") "Invalid function name"
      else
        let args_path = field_path path "args" in
        let rec encode_args index acc = function
          | [] -> Ok (List.rev acc)
          | arg :: rest ->
              let* json = encode_expr (index_path args_path index) arg in
              encode_args (index + 1) (json :: acc) rest
        in
        let* args_json = encode_args 0 [] args in
        Ok (`Assoc [("kind", `String "call");
                    ("name", `String (String.uppercase_ascii name));
                    ("args", `List args_json)])

let encode expr =
  let* json = encode_expr "$" expr in
  Ok (Yojson.Basic.to_string json)
