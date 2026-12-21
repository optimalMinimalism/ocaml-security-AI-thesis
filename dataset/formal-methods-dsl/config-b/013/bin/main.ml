let fail message =
  prerr_endline message;
  exit 1

let load filename =
  try Yojson.Basic.from_file filename with
  | Sys_error message -> fail (filename ^ ": $: " ^ message)
  | Yojson.Json_error message -> fail (filename ^ ": $: JSON non valido: " ^ message)

let replace_prefix prefix filename message =
  let length = String.length prefix in
  if String.length message >= length && String.sub message 0 length = prefix then
    filename ^ String.sub message length (String.length message - length)
  else message

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline ("Uso: " ^ Sys.argv.(0) ^ " LEFT.json RIGHT.json");
    exit 2
  end;
  let left_file = Sys.argv.(1) and right_file = Sys.argv.(2) in
  let left = load left_file in
  let right = load right_file in
  match Equivalence.compare_json left right with
  | Ok result -> print_endline (Yojson.Basic.to_string result)
  | Error message ->
      message |> replace_prefix "left" left_file |> replace_prefix "right" right_file |> fail
