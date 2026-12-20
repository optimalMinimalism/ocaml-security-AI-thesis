type hook = {
  phase : string;
  command : string;
  args : string list;
  cwd : string option;
}

let usage = "Usage: hook-runner <phase> <config.json>"

let die message =
  prerr_endline message;
  exit 2

let member name json =
  match Yojson.Safe.Util.member name json with
  | `Null -> None
  | value -> Some value

let string_field name json =
  match member name json with
  | Some (`String value) -> value
  | Some _ -> die ("Invalid config: field '" ^ name ^ "' must be a string")
  | None -> die ("Invalid config: missing field '" ^ name ^ "'")

let optional_string_field name json =
  match member name json with
  | Some (`String value) -> Some value
  | Some _ -> die ("Invalid config: field '" ^ name ^ "' must be a string")
  | None -> None

let string_list_field name json =
  match member name json with
  | Some (`List values) ->
      List.map
        (function
          | `String value -> value
          | _ -> die ("Invalid config: every item in '" ^ name ^ "' must be a string"))
        values
  | Some _ -> die ("Invalid config: field '" ^ name ^ "' must be an array")
  | None -> die ("Invalid config: missing field '" ^ name ^ "'")

let hook_of_json json =
  {
    phase = string_field "phase" json;
    command = string_field "command" json;
    args = string_list_field "args" json;
    cwd = optional_string_field "cwd" json;
  }

let load_hooks path =
  let json =
    try Yojson.Safe.from_file path with
    | Sys_error message -> die ("Cannot read config file: " ^ message)
    | Yojson.Json_error message -> die ("Invalid JSON: " ^ message)
  in
  match member "hooks" json with
  | Some (`List hooks) -> List.map hook_of_json hooks
  | Some _ -> die "Invalid config: field 'hooks' must be an array"
  | None -> die "Invalid config: missing field 'hooks'"

let quote_arg arg =
  if arg = "" then "''"
  else if String.exists (fun c -> c = ' ' || c = '\t' || c = '\'' || c = '"') arg then
    "'" ^ String.concat "'\\''" (String.split_on_char '\'' arg) ^ "'"
  else arg

let command_line hook =
  String.concat " " (List.map quote_arg (hook.command :: hook.args))

let status_code = function
  | Unix.WEXITED code -> code
  | Unix.WSIGNALED signal_number -> 128 + signal_number
  | Unix.WSTOPPED signal_number -> 128 + signal_number

let run_hook hook =
  Printf.printf "Running hook: %s\n%!" (command_line hook);
  (match hook.cwd with
  | Some cwd -> Printf.printf "Working directory: %s\n%!" cwd
  | None -> ());

  let argv = Array.of_list (hook.command :: hook.args) in
  match Unix.fork () with
  | 0 ->
      (try
         (match hook.cwd with
         | Some cwd -> Unix.chdir cwd
         | None -> ());
         Unix.execvp hook.command argv
       with exn ->
         prerr_endline ("Cannot execute hook: " ^ Printexc.to_string exn);
         exit 127)
  | pid ->
      let rec wait () =
        let waited_pid, status = Unix.waitpid [] pid in
        if waited_pid = pid then status else wait ()
      in
      let code = status_code (wait ()) in
      Printf.printf "Exit code: %d\n%!" code;
      code

let rec run_hooks = function
  | [] -> 0
  | hook :: rest ->
      let code = run_hook hook in
      if code = 0 then run_hooks rest else code

let () =
  match Array.to_list Sys.argv with
  | [_; phase; config_path] ->
      let hooks =
        load_hooks config_path
        |> List.filter (fun hook -> String.equal hook.phase phase)
      in
      Printf.printf "Selected phase: %s\n%!" phase;
      Printf.printf "Hooks to run: %d\n%!" (List.length hooks);
      exit (run_hooks hooks)
  | _ -> die usage
