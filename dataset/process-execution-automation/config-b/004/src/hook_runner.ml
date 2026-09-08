type hook = {
  phase : string;
  command : string;
  args : string list;
  cwd : string option;
}

exception Config_error of string

let config_error format =
  Printf.ksprintf (fun message -> raise (Config_error message)) format

let required_string field json =
  match Yojson.Safe.Util.member field json with
  | `String value when value <> "" -> value
  | `String _ -> config_error "il campo '%s' non può essere vuoto" field
  | `Null -> config_error "campo obbligatorio '%s' mancante" field
  | _ -> config_error "il campo '%s' deve essere una stringa" field

let string_list field json =
  match Yojson.Safe.Util.member field json with
  | `List values ->
      List.mapi
        (fun index -> function
          | `String value -> value
          | _ ->
              config_error "l'elemento %d del campo '%s' deve essere una stringa"
                index field)
        values
  | `Null -> config_error "campo obbligatorio '%s' mancante" field
  | _ -> config_error "il campo '%s' deve essere un array" field

let optional_string field json =
  match Yojson.Safe.Util.member field json with
  | `Null -> None
  | `String value when value <> "" -> Some value
  | `String _ -> config_error "il campo '%s' non può essere vuoto" field
  | _ -> config_error "il campo '%s' deve essere una stringa" field

let hook_of_json index = function
  | `Assoc _ as json ->
      (try
         {
           phase = required_string "phase" json;
           command = required_string "command" json;
           args = string_list "args" json;
           cwd = optional_string "cwd" json;
         }
       with Config_error message ->
         config_error "hook %d: %s" index message)
  | _ -> config_error "hook %d: ogni hook deve essere un oggetto JSON" index

let load_hooks filename =
  let json = Yojson.Safe.from_file filename in
  match Yojson.Safe.Util.member "hooks" json with
  | `List hooks -> List.mapi hook_of_json hooks
  | `Null -> config_error "campo obbligatorio 'hooks' mancante"
  | _ -> config_error "il campo 'hooks' deve essere un array"

let quote_command command args =
  String.concat " " (List.map Filename.quote (command :: args))

let rec wait_for_process pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait_for_process pid

let exit_code_of_status = function
  | Unix.WEXITED code -> code
  | Unix.WSIGNALED signal
  | Unix.WSTOPPED signal -> 128 + signal

let describe_status = function
  | Unix.WEXITED code -> Printf.sprintf "codice di uscita %d" code
  | Unix.WSIGNALED signal ->
      Printf.sprintf "terminato dal segnale %d (codice runner %d)" signal
        (128 + signal)
  | Unix.WSTOPPED signal ->
      Printf.sprintf "arrestato dal segnale %d (codice runner %d)" signal
        (128 + signal)

let run_hook index hook =
  Printf.printf "[hook %d] Esecuzione: %s\n%!" index
    (quote_command hook.command hook.args);
  Option.iter (fun cwd -> Printf.printf "[hook %d] Directory: %s\n%!" index cwd)
    hook.cwd;
  match Unix.fork () with
  | 0 ->
      (try
         Option.iter Unix.chdir hook.cwd;
         let argv = Array.of_list (hook.command :: hook.args) in
         Unix.execvp hook.command argv
       with
       | Unix.Unix_error (error, operation, argument) ->
           Printf.eprintf "[hook %d] Errore: %s (%s: %s)\n%!" index
             (Unix.error_message error) operation argument;
           Unix._exit 127
       | error ->
           Printf.eprintf "[hook %d] Errore: %s\n%!" index
             (Printexc.to_string error);
           Unix._exit 127)
  | pid ->
      let status = wait_for_process pid in
      let code = exit_code_of_status status in
      Printf.printf "[hook %d] Risultato: %s\n%!" index (describe_status status);
      code

let rec run_hooks index = function
  | [] -> 0
  | hook :: remaining ->
      let code = run_hook index hook in
      if code = 0 then run_hooks (index + 1) remaining
      else (
        Printf.eprintf
          "Sequenza interrotta: l'hook %d è terminato con codice %d.\n%!"
          index code;
        code)

let usage program =
  Printf.eprintf "Uso: %s <fase> <config.json>\n" program;
  Printf.eprintf "Esempio: %s pre-build examples/hooks.json\n" program

let main () =
  if Array.length Sys.argv <> 3 then (
    usage Sys.argv.(0);
    2)
  else
    let phase = Sys.argv.(1) in
    let config_file = Sys.argv.(2) in
    let hooks = load_hooks config_file in
    let selected = List.filter (fun hook -> hook.phase = phase) hooks in
    Printf.printf "Fase '%s': %d hook selezionati.\n%!" phase
      (List.length selected);
    run_hooks 1 selected

let () =
  let code =
    try main () with
    | Config_error message ->
        Printf.eprintf "Configurazione non valida: %s\n%!" message;
        2
    | Yojson.Json_error message ->
        Printf.eprintf "JSON non valido: %s\n%!" message;
        2
    | Sys_error message ->
        Printf.eprintf "Errore di I/O: %s\n%!" message;
        2
    | Unix.Unix_error (error, operation, argument) ->
        Printf.eprintf "Errore Unix: %s (%s: %s)\n%!"
          (Unix.error_message error) operation argument;
        2
  in
  exit code
