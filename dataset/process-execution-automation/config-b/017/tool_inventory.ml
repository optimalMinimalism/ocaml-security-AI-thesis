type stream = Stdout | Stderr

type tool = {
  name : string;
  program : string;
  args : string list;
  cwd : string;
  version_stream : stream;
}

type result_status =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Start_error of string
  | Collection_error of string

type result = {
  name : string;
  version : string option;
  stdout : string;
  stderr : string;
  status : result_status;
}

let config_of_json json =
  let fail message = invalid_arg ("configurazione: " ^ message) in
  let get fields key =
    match List.assoc_opt key fields with
    | Some value -> value
    | None -> fail ("campo mancante: " ^ key)
  in
  let string key = function
    | `String value -> value
    | _ -> fail (key ^ " deve essere una stringa")
  in
  let parse_tool = function
    | `Assoc fields ->
        let name = string "name" (get fields "name") in
        let program = string "program" (get fields "program") in
        let cwd = string "cwd" (get fields "cwd") in
        let args = match get fields "args" with
          | `List values -> List.map (string "args") values
          | _ -> fail "args deve essere un array di stringhe"
        in
        let version_stream = match get fields "version_stream" with
          | `String "stdout" -> Stdout
          | `String "stderr" -> Stderr
          | _ -> fail "version_stream deve essere stdout o stderr"
        in
        { name; program; args; cwd; version_stream }
    | _ -> fail "ogni strumento deve essere un oggetto"
  in
  match json with
  | `List tools -> List.map parse_tool tools
  | _ -> fail "la radice deve essere un array"

let report_to_json results =
  let status_json = function
    | Exited code -> `Assoc ["kind", `String "exited"; "code", `Int code]
    | Signaled signal -> `Assoc ["kind", `String "signaled"; "signal", `Int signal]
    | Stopped signal -> `Assoc ["kind", `String "stopped"; "signal", `Int signal]
    | Start_error message -> `Assoc ["kind", `String "start_error"; "message", `String message]
    | Collection_error message -> `Assoc ["kind", `String "collection_error"; "message", `String message]
  in
  `List (List.map (fun (item : result) ->
    `Assoc [
      "name", `String item.name;
      "version", (match item.version with None -> `Null | Some s -> `String s);
      "stdout", `String item.stdout;
      "stderr", `String item.stderr;
      "status", status_json item.status
    ]) results)

let error_message = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s: %s%s" operation (Unix.error_message error)
        (if argument = "" then "" else ": " ^ argument)
  | exn -> Printexc.to_string exn

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let rec wait pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let rec write_all fd text offset =
  if offset < String.length text then
    try
      let count = Unix.write_substring fd text offset (String.length text - offset) in
      if count = 0 then raise End_of_file;
      write_all fd text (offset + count)
    with Unix.Unix_error (Unix.EINTR, _, _) -> write_all fd text offset

let first_nonempty text =
  let rec find = function
    | [] -> None
    | line :: rest ->
        let trimmed = String.trim line in
        if trimmed = "" then find rest else Some trimmed
  in
  find (String.split_on_char '\n' text)

let run_one (tool : tool) =
  let stdout_buffer = Buffer.create 256 in
  let stderr_buffer = Buffer.create 256 in
  let startup_buffer = Buffer.create 128 in
  let descriptors = ref [] in
  let child = ref None in
  let track fd = descriptors := fd :: !descriptors; fd in
  let pipe () =
    let read_end, write_end = Unix.pipe ~cloexec:true () in
    ignore (track read_end); ignore (track write_end);
    read_end, write_end
  in
  let close fd =
    close_noerr fd;
    descriptors := List.filter (fun other -> other <> fd) !descriptors
  in
  let cleanup () = List.iter close_noerr !descriptors; descriptors := [] in
  let finish status =
    let stdout = Buffer.contents stdout_buffer in
    let stderr = Buffer.contents stderr_buffer in
    let version = first_nonempty (match tool.version_stream with Stdout -> stdout | Stderr -> stderr) in
    { name = tool.name; version; stdout; stderr; status }
  in
  try
    let out_r, out_w = pipe () in
    let err_r, err_w = pipe () in
    let start_r, start_w = pipe () in
    let pid = Unix.fork () in
    if pid = 0 then begin
      close_noerr out_r; close_noerr err_r; close_noerr start_r;
      (try
         Unix.chdir tool.cwd;
         Unix.dup2 out_w Unix.stdout;
         Unix.dup2 err_w Unix.stderr;
         close_noerr out_w; close_noerr err_w;
         Unix.execvp tool.program (Array.of_list (tool.program :: tool.args))
       with exn ->
         (try write_all start_w (error_message exn) 0 with _ -> ());
         Unix._exit 127)
    end;
    child := Some pid;
    close out_w; close err_w; close start_w;
    let active = ref [out_r, stdout_buffer; err_r, stderr_buffer; start_r, startup_buffer] in
    let chunk = Bytes.create 8192 in
    while !active <> [] do
      let ready =
        try let r, _, _ = Unix.select (List.map fst !active) [] [] (-1.) in r
        with Unix.Unix_error (Unix.EINTR, _, _) -> []
      in
      List.iter (fun fd ->
        let buffer = List.assoc fd !active in
        let count =
          try Unix.read fd chunk 0 (Bytes.length chunk)
          with Unix.Unix_error (Unix.EINTR, _, _) -> -1
        in
        if count = 0 then begin
          close fd;
          active := List.filter (fun (other, _) -> other <> fd) !active
        end else if count > 0 then Buffer.add_subbytes buffer chunk 0 count
      ) ready
    done;
    let process_status = wait pid in
    child := None;
    cleanup ();
    let status =
      if Buffer.length startup_buffer > 0 then Start_error (Buffer.contents startup_buffer)
      else match process_status with
        | Unix.WEXITED code -> Exited code
        | Unix.WSIGNALED signal -> Signaled signal
        | Unix.WSTOPPED signal -> Stopped signal
    in
    finish status
  with exn ->
    cleanup ();
    (match !child with
     | None -> ()
     | Some pid ->
         (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
         (try ignore (wait pid) with Unix.Unix_error _ -> ());
         child := None);
    finish (match !child with _ -> Collection_error (error_message exn))

let run tools = List.map run_one tools
