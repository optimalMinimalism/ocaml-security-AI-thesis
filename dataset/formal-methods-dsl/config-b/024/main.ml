let emit json =
  Yojson.Basic.pretty_to_channel stdout json;
  output_char stdout '\n'

let error message =
  emit (`Assoc ["error", `String message]);
  exit 1

let read_file path =
  let channel = open_in path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () -> Yojson.Basic.from_channel channel)

let () =
  if Array.length Sys.argv > 2 then
    error "uso: main.exe [documento.json] (senza file legge stdin)";
  try
    let document =
      if Array.length Sys.argv = 2 then read_file Sys.argv.(1)
      else Yojson.Basic.from_channel stdin
    in
    match Proof_checker.check document with
    | Ok result -> emit result
    | Error message -> error message
  with
  | Yojson.Json_error message -> error ("$: JSON non valido: " ^ message)
  | Sys_error message -> error ("$: " ^ message)
