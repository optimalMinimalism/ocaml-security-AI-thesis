type command = {
  program : string;
  args : string list;
}

type plan = {
  archive_path : string;
  tar : command;
  rsync : command option;
}

let path_is_absolute path = String.length path > 0 && path.[0] = '/'

let absolute_path path =
  if path_is_absolute path then path else Filename.concat (Sys.getcwd ()) path

let rec ensure_directory path =
  if Sys.file_exists path then
    if Sys.is_directory path then Ok () else Error (path ^ " esiste ma non e' una directory.")
  else (
    let parent = Filename.dirname path in
    if parent <> path then
      match ensure_directory parent with
      | Error _ as error -> error
      | Ok () ->
          Unix.mkdir path 0o755;
          Ok ()
    else (
      Unix.mkdir path 0o755;
      Ok ()))

let trim_trailing_separators path =
  let rec loop index =
    if index > 0 && path.[index] = Filename.dir_sep.[0] then loop (index - 1) else index
  in
  let last = loop (String.length path - 1) in
  String.sub path 0 (last + 1)

let sanitize_label label =
  let sanitize_char = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '_' | '.' as c -> c
    | _ -> '_'
  in
  String.map sanitize_char label

let current_date () =
  let tm = Unix.localtime (Unix.time ()) in
  Printf.sprintf "%04d-%02d-%02d" (tm.Unix.tm_year + 1900) (tm.Unix.tm_mon + 1)
    tm.Unix.tm_mday

let quote_for_display s =
  if s = "" then "''"
  else
    let needs_quote =
      String.exists
        (function
          | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '/' | '.' | '_' | '-' | ':' | '@' ->
              false
          | _ -> true)
        s
    in
    if not needs_quote then s
    else "'" ^ String.concat "'\\''" (String.split_on_char '\'' s) ^ "'"

let command_to_string command =
  String.concat " " (List.map quote_for_display (command.program :: command.args))

let build config =
  try
    if not (Sys.file_exists config.Config.source) then
      Error ("La directory sorgente non esiste: " ^ config.source)
    else if not (Sys.is_directory config.source) then
      Error ("Il percorso sorgente non e' una directory: " ^ config.source)
    else
      let output_dir = absolute_path config.output in
      match ensure_directory output_dir with
      | Error _ as error -> error
      | Ok () ->
          let archive_name =
            Printf.sprintf "%s_%s.tar.gz" (sanitize_label config.label) (current_date ())
          in
          let archive_path = Filename.concat output_dir archive_name in
          let source = absolute_path (trim_trailing_separators config.source) in
          let source_parent = Filename.dirname source in
          let source_name = Filename.basename source in
          let exclude_args =
            List.concat_map (fun pattern -> [ "--exclude"; pattern ]) config.excludes
          in
          let tar_args =
            [ "-czf"; archive_path ] @ exclude_args @ [ "-C"; source_parent; source_name ]
          in
          let tar = { program = "tar"; args = tar_args } in
          let rsync =
            Option.map
              (fun destination -> { program = "rsync"; args = [ "-av"; archive_path; destination ] })
              config.destination
          in
          Ok { archive_path; tar; rsync }
  with
  | Unix.Unix_error (error, function_name, argument) ->
      Error
        (Printf.sprintf "Errore Unix in %s(%s): %s" function_name argument
           (Unix.error_message error))
  | Sys_error message -> Error message
