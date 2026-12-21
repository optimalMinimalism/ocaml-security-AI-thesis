let read_json file =
  try Ok (Yojson.Basic.from_file file) with
  | Sys_error message -> Error (Printf.sprintf "%s: $: %s" file message)
  | Yojson.Json_error message ->
      Error (Printf.sprintf "%s: $ (sintassi JSON): %s" file message)

let run left_file right_file =
  match read_json left_file with
  | Error message -> Error message
  | Ok left ->
      match read_json right_file with
      | Error message -> Error message
      | Ok right ->
          Equivalence.compare_json_named
            ~left_name:left_file ~right_name:right_file left right

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main.exe LEFT.json RIGHT.json";
    exit 2
  end;
  match run Sys.argv.(1) Sys.argv.(2) with
  | Ok result ->
      Yojson.Basic.pretty_to_channel stdout result;
      output_char stdout '\n'
  | Error message ->
      Yojson.Basic.to_channel stderr (`Assoc ["error", `String message]);
      output_char stderr '\n';
      exit 2
