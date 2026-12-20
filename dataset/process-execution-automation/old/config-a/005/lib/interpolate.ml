open Model

exception Undefined_variable of string
exception Invalid_reference of string

let expand variables text =
  let length = String.length text in
  let output = Buffer.create length in
  let rec copy position =
    if position >= length then Buffer.contents output
    else if
      text.[position] = '$'
      && position + 1 < length
      && text.[position + 1] = '{'
    then
      match String.index_from_opt text (position + 2) '}' with
      | None ->
          raise
            (Invalid_reference
               (Printf.sprintf "riferimento a variabile non chiuso in %S" text))
      | Some closing ->
          let name = String.sub text (position + 2) (closing - position - 2) in
          if name = "" then raise (Invalid_reference "nome di variabile vuoto")
          else
            let value =
              match String_map.find_opt name variables with
              | Some value -> value
              | None -> raise (Undefined_variable name)
            in
            Buffer.add_string output value;
            copy (closing + 1)
    else (
      Buffer.add_char output text.[position];
      copy (position + 1))
  in
  copy 0

let expand_map_values variables values =
  String_map.map (expand variables) values
