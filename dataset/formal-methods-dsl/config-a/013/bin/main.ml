let fail message =
  prerr_endline message;
  exit 1

let load filename =
  try Yojson.Basic.from_file filename with
  | Yojson.Json_error message -> fail (filename ^ ": $: " ^ message)
  | Sys_error message -> fail (filename ^ ": $: " ^ message)

let replace_prefix prefix replacement text =
  let length = String.length prefix in
  if String.length text >= length && String.sub text 0 length = prefix then
    replacement ^ String.sub text length (String.length text - length)
  else text

let () =
  if Array.length Sys.argv <> 3 then fail ("Uso: " ^ Sys.argv.(0) ^ " LEFT.json RIGHT.json");
  let left_file = Sys.argv.(1) in
  let right_file = Sys.argv.(2) in
  let left = load left_file in
  let right = load right_file in
  match Equivalence.compare_json left right with
  | Ok result -> print_endline (Yojson.Basic.to_string result)
  | Error message ->
      let message = replace_prefix "left:" (left_file ^ ":") message in
      let message = replace_prefix "right:" (right_file ^ ":") message in
      fail message
