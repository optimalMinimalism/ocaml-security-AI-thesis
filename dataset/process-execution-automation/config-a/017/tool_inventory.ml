type stream = Stdout | Stderr

type tool = {
  name : string;
  program : string;
  args : string list;
  cwd : string;
  version_stream : stream;
}

type outcome =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Launch_error of string

type result = {
  name : string;
  version : string option;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

let config_of_json json =
  let open Yojson.Basic.Util in
  json |> to_list |> List.map (fun item ->
    let version_stream =
      match item |> member "version_stream" |> to_string with
      | "stdout" -> Stdout
      | "stderr" -> Stderr
      | value -> invalid_arg ("Invalid version_stream: " ^ value)
    in
    { name = item |> member "name" |> to_string;
      program = item |> member "program" |> to_string;
      args = item |> member "args" |> to_list |> List.map to_string;
      cwd = item |> member "cwd" |> to_string;
      version_stream })

let outcome_to_json = function
  | Exited code -> `Assoc ["kind", `String "exited"; "code", `Int code]
  | Signaled signal -> `Assoc ["kind", `String "signaled"; "signal", `Int signal]
  | Stopped signal -> `Assoc ["kind", `String "stopped"; "signal", `Int signal]
  | Launch_error message -> `Assoc ["kind", `String "launch_error"; "message", `String message]

let report_to_json results =
  `List (List.map (fun (r : result) ->
    `Assoc [
      "name", `String r.name;
      "version", (match r.version with None -> `Null | Some v -> `String v);
      "stdout", `String r.stdout;
      "stderr", `String r.stderr;
      "outcome", outcome_to_json r.outcome
    ]) results)

let first_nonempty text =
  String.split_on_char '\n' text
  |> List.find_map (fun line ->
       let line = String.trim line in
       if line = "" then None else Some line)

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let rec wait pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let run_one (tool : tool) =
  let make_result stdout stderr outcome =
    let selected = match tool.version_stream with Stdout -> stdout | Stderr -> stderr in
    { name = tool.name; version = first_nonempty selected; stdout; stderr; outcome }
  in
  let opened = ref [] in
  let pipe () =
    let a, b = Unix.pipe ~cloexec:true () in
    opened := a :: b :: !opened;
    a, b
  in
  try
    let out_r, out_w = pipe () in
    let err_r, err_w = pipe () in
    let launch_r, launch_w = pipe () in
    let pid = Unix.fork () in
    if pid = 0 then begin
      close_noerr out_r; close_noerr err_r; close_noerr launch_r;
      (try
         Unix.chdir tool.cwd;
         Unix.dup2 out_w Unix.stdout;
         Unix.dup2 err_w Unix.stderr;
         close_noerr out_w; close_noerr err_w;
         Unix.execvp tool.program (Array.of_list (tool.program :: tool.args))
       with exn ->
         let message = Printexc.to_string exn in
         let bytes = Bytes.of_string message in
         let rec write offset =
           if offset < Bytes.length bytes then
             try
               let n = Unix.write launch_w bytes offset (Bytes.length bytes - offset) in
               if n > 0 then write (offset + n)
             with Unix.Unix_error (Unix.EINTR, _, _) -> write offset
         in
         (try write 0 with _ -> ());
         Unix._exit 127)
    end;
    close_noerr out_w; close_noerr err_w; close_noerr launch_w;
    let out = Buffer.create 256 and err = Buffer.create 256 and launch = Buffer.create 128 in
    let active = ref [out_r, out; err_r, err; launch_r, launch] in
    let chunk = Bytes.create 4096 in
    while !active <> [] do
      let ready =
        try let r, _, _ = Unix.select (List.map fst !active) [] [] (-1.) in r
        with Unix.Unix_error (Unix.EINTR, _, _) -> []
      in
      List.iter (fun fd ->
        let buffer = List.assoc fd !active in
        let n = try Unix.read fd chunk 0 (Bytes.length chunk)
          with Unix.Unix_error (Unix.EINTR, _, _) -> -1 in
        if n = 0 then begin
          close_noerr fd;
          active := List.filter (fun (other, _) -> other <> fd) !active
        end else if n > 0 then Buffer.add_subbytes buffer chunk 0 n
      ) ready
    done;
    let status = wait pid in
    let outcome =
      if Buffer.length launch > 0 then Launch_error (Buffer.contents launch)
      else match status with
        | Unix.WEXITED n -> Exited n
        | Unix.WSIGNALED n -> Signaled n
        | Unix.WSTOPPED n -> Stopped n
    in
    make_result (Buffer.contents out) (Buffer.contents err) outcome
  with Unix.Unix_error (error, operation, argument) ->
    List.iter close_noerr !opened;
    make_result "" "" (Launch_error (Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message error)))

let run tools = List.map run_one tools
