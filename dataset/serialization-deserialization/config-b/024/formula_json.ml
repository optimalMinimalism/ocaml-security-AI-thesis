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
let index_path path index = Printf.sprintf "%s[%d]" path index

let is_letter = function
  | 'a' .. 'z' | 'A' .. 'Z' -> true
  | _ -> false

let is_digit = function '0' .. '9' -> true | _ -> false

let valid_name text =
  String.length text > 0 && String.for_all is_letter text

let valid_address text =
  let length = String.length text in
  let rec letters i =
    if i < length && is_letter text.[i] then letters (i + 1) else i
  in
  let first_digit = letters 0 in
  first_digit > 0 && first_digit < length
  && text.[first_digit] >= '1' && text.[first_digit] <= '9'
  && String.for_all is_digit
       (String.sub text first_digit (length - first_digit))

let finite value =
  match classify_float value with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let normalize path predicate description value =
  if predicate value then Ok (String.uppercase_ascii value)
  else fail path description

let normalize_address path value =
  normalize path valid_address "Indirizzo di cella non valido" value

let normalize_name path value =
  normalize path valid_name "Nome di funzione non valido" value

(* Basic stores integer tokens as machine integers. Rewrite integer tokens
   to floating-point tokens before parsing, so large finite JSON integers
   are accepted as floats too. This scanner also rejects non-JSON tokens.
   Strings are copied verbatim and never rewritten. *)
exception Invalid_json of string

let prepare_json source =
  let length = String.length source in
  let buffer = Buffer.create length in
  let invalid () = raise (Invalid_json "Sintassi JSON non valida") in
  let copy start stop = Buffer.add_substring buffer source start (stop - start) in
  let delimiter = function
    | ' ' | '\t' | '\r' | '\n' | ',' | ']' | '}' | ':' | '[' | '{' -> true
    | _ -> false
  in
  let check_end i =
    if i < length && not (delimiter source.[i]) then invalid ()
  in
  let rec digits i =
    if i < length && is_digit source.[i] then digits (i + 1) else i
  in
  let hex = function
    | '0' .. '9' | 'a' .. 'f' | 'A' .. 'F' -> true
    | _ -> false
  in
  let rec string_end i =
    if i >= length then invalid ();
    match source.[i] with
    | '"' -> i + 1
    | '\\' ->
        if i + 1 >= length then invalid ();
        (match source.[i + 1] with
         | '"' | '\\' | '/' | 'b' | 'f' | 'n' | 'r' | 't' ->
             string_end (i + 2)
         | 'u' ->
             if i + 5 >= length then invalid ();
             for j = i + 2 to i + 5 do
               if not (hex source.[j]) then invalid ()
             done;
             string_end (i + 6)
         | _ -> invalid ())
    | c when Char.code c < 32 -> invalid ()
    | _ -> string_end (i + 1)
  in
  let number_end start =
    let i = if source.[start] = '-' then start + 1 else start in
    if i >= length then invalid ();
    let integral_end =
      match source.[i] with
      | '0' -> i + 1
      | '1' .. '9' -> digits (i + 1)
      | _ -> invalid ()
    in
    let fractional_end, has_fraction =
      if integral_end < length && source.[integral_end] = '.' then (
        let stop = digits (integral_end + 1) in
        if stop = integral_end + 1 then invalid ();
        stop, true
      ) else integral_end, false
    in
    let stop, has_exponent =
      if fractional_end < length
         && (source.[fractional_end] = 'e' || source.[fractional_end] = 'E')
      then (
        let first = fractional_end + 1 in
        let first =
          if first < length && (source.[first] = '+' || source.[first] = '-')
          then first + 1 else first
        in
        let stop = digits first in
        if stop = first then invalid ();
        stop, true
      ) else fractional_end, false
    in
    check_end stop;
    copy start stop;
    if not has_fraction && not has_exponent then Buffer.add_string buffer ".0";
    stop
  in
  let keyword start word =
    let stop = start + String.length word in
    if stop > length || String.sub source start (String.length word) <> word
    then invalid ();
    check_end stop;
    copy start stop;
    stop
  in
  let rec scan i =
    if i < length then
      let next =
        match source.[i] with
        | '"' -> let stop = string_end (i + 1) in copy i stop; stop
        | '-' | '0' .. '9' -> number_end i
        | 't' -> keyword i "true"
        | 'f' -> keyword i "false"
        | 'n' -> keyword i "null"
        | ' ' | '\t' | '\r' | '\n' | '[' | ']' | '{' | '}' | ',' | ':' ->
            Buffer.add_char buffer source.[i]; i + 1
        | _ -> invalid ()
      in
      scan next
  in
  scan 0;
  Buffer.contents buffer

let member path fields name =
  match List.assoc_opt name fields with
  | Some value -> Ok value
  | None -> fail (field_path path name) "Champ obligatoire absent"

let string_value path = function
  | `String value -> Ok value
  | _ -> fail path "Chaîne attendue"

let string_member path fields name =
  let* value = member path fields name in
  string_value (field_path path name) value

let operator_of_string path = function
  | "+" -> Ok Add
  | "-" -> Ok Subtract
  | "*" -> Ok Multiply
  | "/" -> Ok Divide
  | _ -> fail path "Operatore non valido: attesi +, -, * o /"

let operator_string = function
  | Add -> "+"
  | Subtract -> "-"
  | Multiply -> "*"
  | Divide -> "/"

let map_indexed_result f values =
  let rec loop index reversed = function
    | [] -> Ok (List.rev reversed)
    | value :: rest ->
        let* converted = f index value in
        loop (index + 1) (converted :: reversed) rest
  in
  loop 0 [] values

let rec of_json path = function
  | `Assoc fields ->
      let* kind = string_member path fields "kind" in
      (match kind with
       | "number" ->
           let value_path = field_path path "value" in
           let* value = member path fields "value" in
           let* number =
             match value with
             | `Int value -> Ok (float_of_int value)
             | `Float value -> Ok value
             | _ -> fail value_path "Numero JSON atteso"
           in
           if finite number then Ok (Number number)
           else fail value_path "Il numero deve essere finito"
       | "cell" ->
           let* address = string_member path fields "address" in
           let* address = normalize_address (field_path path "address") address in
           Ok (Cell address)
       | "binary" ->
           let* text = string_member path fields "op" in
           let* op = operator_of_string (field_path path "op") text in
           let* left_json = member path fields "left" in
           let* left = of_json (field_path path "left") left_json in
           let* right_json = member path fields "right" in
           let* right = of_json (field_path path "right") right_json in
           Ok (Binary (op, left, right))
       | "call" ->
           let* name = string_member path fields "name" in
           let* name = normalize_name (field_path path "name") name in
           let args_path = field_path path "args" in
           let* args_json = member path fields "args" in
           let* args =
             match args_json with
             | `List values ->
                 map_indexed_result
                   (fun i value -> of_json (index_path args_path i) value) values
             | _ -> fail args_path "Array atteso"
           in
           Ok (Call (name, args))
       | _ -> fail (field_path path "kind") "Tipo di espressione sconosciuto")
  | _ -> fail path "Oggetto espressione atteso"

let rec to_json path expression : (Yojson.Basic.t, error) result =
  match expression with
  | Number value ->
      if finite value then
        Ok (`Assoc ["kind", `String "number"; "value", `Float value])
      else fail (field_path path "value") "Il numero deve essere finito"
  | Cell address ->
      let* address = normalize_address (field_path path "address") address in
      Ok (`Assoc ["kind", `String "cell"; "address", `String address])
  | Binary (op, left, right) ->
      let* left = to_json (field_path path "left") left in
      let* right = to_json (field_path path "right") right in
      Ok (`Assoc ["kind", `String "binary";
                  "op", `String (operator_string op);
                  "left", left; "right", right])
  | Call (name, args) ->
      let* name = normalize_name (field_path path "name") name in
      let* args = map_indexed_result
          (fun i arg -> to_json (index_path (field_path path "args") i) arg) args in
      Ok (`Assoc ["kind", `String "call";
                  "name", `String name; "args", `List args])

let decode source =
  let parsed =
    try Ok (Yojson.Basic.from_string (prepare_json source)) with
    | Invalid_json message -> fail "$" message
    | Yojson.Json_error message -> fail "$" message
  in
  let* json = parsed in
  of_json "$" json

let encode expression =
  let* json = to_json "$" expression in
  Ok (Yojson.Basic.to_string json)
