type command =
  { program : string
  ; argv : string array
  }

type plan =
  { archive_path : string
  ; tar : command
  ; rsync : command option
  }

let mkdir_p path =
  let rec loop dir =
    if dir = "" || dir = "." || Sys.file_exists dir then
      ()
    else begin
      loop (Filename.dirname dir);
      Unix.mkdir dir 0o755
    end
  in
  loop path

let sanitize_label label =
  let is_allowed = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '_' | '.' -> true
    | _ -> false
  in
  let bytes = Bytes.of_string label in
  for i = 0 to Bytes.length bytes - 1 do
    if not (is_allowed (Bytes.get bytes i)) then Bytes.set bytes i '_'
  done;
  match Bytes.to_string bytes with
  | "" -> "backup"
  | sanitized -> sanitized

let current_timestamp () =
  let tm = Unix.localtime (Unix.time ()) in
  Printf.sprintf
    "%04d%02d%02d-%02d%02d%02d"
    (tm.Unix.tm_year + 1900)
    (tm.Unix.tm_mon + 1)
    tm.Unix.tm_mday
    tm.Unix.tm_hour
    tm.Unix.tm_min
    tm.Unix.tm_sec

let archive_name ~label =
  Printf.sprintf "%s-%s.tar.gz" (sanitize_label label) (current_timestamp ())

let make_tar_command ~source ~archive_path ~excludes =
  let source_dir = Filename.dirname source in
  let source_base = Filename.basename source in
  let exclude_args =
    excludes
    |> List.map (fun pattern -> [ "--exclude"; pattern ])
    |> List.flatten
  in
  let args = [ "tar"; "-czf"; archive_path ] @ exclude_args @ [ "-C"; source_dir; source_base ] in
  { program = "tar"; argv = Array.of_list args }

let make_rsync_command ~archive_path ~destination =
  { program = "rsync"; argv = [| "rsync"; "-av"; archive_path; destination |] }

let build (config : Config.t) =
  mkdir_p config.output;
  let archive_path = Filename.concat config.output (archive_name ~label:config.label) in
  let tar = make_tar_command ~source:config.source ~archive_path ~excludes:config.excludes in
  let rsync =
    Option.map
      (fun destination -> make_rsync_command ~archive_path ~destination)
      config.destination
  in
  { archive_path; tar; rsync }

let quote_arg arg =
  if arg = "" then
    "''"
  else
    let needs_quotes =
      String.exists
        (function
          | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '/' | '.' | '_' | '-' | ':' | '=' -> false
          | _ -> true)
        arg
    in
    if not needs_quotes then
      arg
    else
      "'" ^ String.concat "'\\''" (String.split_on_char '\'' arg) ^ "'"

let command_to_string command =
  command.argv |> Array.to_list |> List.map quote_arg |> String.concat " "
