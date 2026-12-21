type outcome =
  | Not_started
  | Exited of int
  | Signaled of int
  | Start_error of string

type stage = {
  name : string;
  program : string;
  args : string list;
  mutable log : string option;
  mutable pid : int option;
  mutable outcome : outcome;
}

type config = {
  input_file : string;
  output_file : string;
  log_dir : string;
  stages : stage array;
}

let fail message = failwith message

let field key = function
  | `Assoc fields ->
      (match List.assoc_opt key fields with
       | Some value -> value
       | None -> fail ("Missing field: " ^ key))
  | _ -> fail "Expected a JSON object"

let string = function
  | `String value -> value
  | _ -> fail "Expected a JSON string"

let array = function
  | `List values -> values
  | _ -> fail "Expected a JSON array"

let parse path =
  let json = Yojson.Basic.from_file path in
  let names = Hashtbl.create 16 in
  let stages =
    field "stages" json |> array |> List.map (fun value ->
      let name = field "name" value |> string in
      let program = field "program" value |> string in
      let args = field "args" value |> array |> List.map string in
      if Hashtbl.mem names name then fail ("Duplicate stage name: " ^ name);
      Hashtbl.add names name ();
      if program = "" then fail "A stage program cannot be empty";
      List.iter (fun s ->
        if String.contains s '\000' then fail "NUL in program or argument")
        (program :: args);
      { name; program; args; log = None; pid = None; outcome = Not_started })
    |> Array.of_list
  in
  if Array.length stages = 0 then fail "stages must not be empty";
  { input_file = field "input_file" json |> string;
    output_file = field "output_file" json |> string;
    log_dir = field "log_dir" json |> string;
    stages }

let rec mkdir_p path =
  if Sys.file_exists path then begin
    if not (Sys.is_directory path) then fail (path ^ " is not a directory")
  end else begin
    let parent = Filename.dirname path in
    if parent <> path then mkdir_p parent;
    try Unix.mkdir path 0o755 with
    | Unix.Unix_error (Unix.EEXIST, _, _) ->
        if not (Sys.is_directory path) then fail (path ^ " is not a directory")
  end

let rec wait pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let outcome_of_status = function
  | Unix.WEXITED code -> Exited code
  | Unix.WSIGNALED signal -> Signaled signal
  | Unix.WSTOPPED signal -> Signaled signal

let close_noerr fd = try Unix.close fd with _ -> ()

let run config =
  let descriptors = ref [] in
  let own fd = descriptors := fd :: !descriptors; fd in
  let close_owned fd =
    descriptors := List.filter ((<>) fd) !descriptors;
    close_noerr fd
  in
  let close_all () =
    let fds = !descriptors in
    descriptors := [];
    List.iter close_noerr fds
  in
  let open_file path flags perm =
    own (Unix.openfile path (Unix.O_CLOEXEC :: flags) perm)
  in
  let pipe () =
    let rd, wr = Unix.pipe ~cloexec:true () in
    ignore (own rd); ignore (own wr);
    rd, wr
  in
  let reap stage =
    match stage.pid with
    | None -> ()
    | Some pid ->
        let status = wait pid in
        stage.pid <- None;
        (match stage.outcome with
         | Start_error _ -> ()
         | _ -> stage.outcome <- outcome_of_status status)
  in
  let abort () =
    Array.iter (fun stage ->
      match stage.pid with
      | None -> ()
      | Some pid -> (try Unix.kill pid Sys.sigkill with _ -> ())) config.stages;
    close_all ();
    Array.iter (fun stage -> try reap stage with _ -> ()) config.stages
  in
  let spawn stage stdin_fd stdout_fd stderr_fd =
    let error_rd, error_wr = pipe () in
    let pid = Unix.fork () in
    if pid = 0 then begin
      let report_exception exn =
        let text = Printexc.to_string exn in
        let rec write offset =
          if offset < String.length text then
            try
              let count = Unix.write_substring error_wr text offset
                (String.length text - offset) in
              if count > 0 then write (offset + count)
            with Unix.Unix_error (Unix.EINTR, _, _) -> write offset
        in
        (try write 0 with _ -> ());
        Unix._exit 127
      in
      try
        Unix.dup2 ~cloexec:false stdin_fd Unix.stdin;
        Unix.dup2 ~cloexec:false stdout_fd Unix.stdout;
        Unix.dup2 ~cloexec:false stderr_fd Unix.stderr;
        List.iter (fun fd ->
          if fd <> error_wr && fd <> Unix.stdin &&
             fd <> Unix.stdout && fd <> Unix.stderr then close_noerr fd)
          !descriptors;
        Unix.execvp stage.program (Array.of_list (stage.program :: stage.args))
      with exn -> report_exception exn
    end else begin
      stage.pid <- Some pid;
      close_owned error_wr;
      let buffer = Buffer.create 128 in
      let bytes = Bytes.create 1024 in
      let rec read () =
        let count =
          let rec attempt () =
            try Unix.read error_rd bytes 0 (Bytes.length bytes) with
            | Unix.Unix_error (Unix.EINTR, _, _) -> attempt ()
          in attempt ()
        in
        if count > 0 then begin Buffer.add_subbytes buffer bytes 0 count; read () end
      in
      read ();
      close_owned error_rd;
      if Buffer.length buffer > 0 then begin
        let message = Buffer.contents buffer in
        stage.outcome <- Start_error message;
        fail ("Cannot start stage " ^ stage.name ^ ": " ^ message)
      end
    end
  in
  try
    mkdir_p config.log_dir;
    let input = open_file config.input_file [Unix.O_RDONLY] 0 in
    let output = open_file config.output_file [Unix.O_WRONLY; Unix.O_CREAT] 0o644 in
    let logs = Array.mapi (fun index stage ->
      let path = Filename.concat config.log_dir
        (Printf.sprintf "%03d.stderr" (index + 1)) in
      stage.log <- Some path;
      open_file path [Unix.O_WRONLY; Unix.O_CREAT] 0o644) config.stages
    in
    (* Check inode aliases before truncating any destination. *)
    let seen = Hashtbl.create 16 in
    List.iter (fun fd ->
      let st = Unix.fstat fd in
      let key = st.Unix.st_dev, st.Unix.st_ino in
      if Hashtbl.mem seen key then fail "Input, output and log files must be distinct";
      Hashtbl.add seen key ()) (input :: output :: Array.to_list logs);
    List.iter (fun fd ->
      let st = Unix.fstat fd in
      if st.Unix.st_kind <> Unix.S_REG then fail "Destinations must be regular files")
      (output :: Array.to_list logs);
    List.iter (fun fd -> Unix.ftruncate fd 0) (output :: Array.to_list logs);
    let count = Array.length config.stages in
    let links = Array.init (count - 1) (fun _ -> pipe ()) in
    Array.iteri (fun index stage ->
      let source = if index = 0 then input else fst links.(index - 1) in
      let destination = if index = count - 1 then output else snd links.(index) in
      (try spawn stage source destination logs.(index) with exn ->
        (match stage.pid, stage.outcome with
         | None, _ -> stage.outcome <- Start_error (Printexc.to_string exn)
         | _ -> ());
        raise exn)) config.stages;
    close_all ();
    Array.iter reap config.stages;
    None
  with exn ->
    abort ();
    Some (Printexc.to_string exn)

let json_string_option = function None -> `Null | Some s -> `String s

let stage_json stage =
  let details = match stage.outcome with
    | Not_started -> ["status", `String "not_started"]
    | Exited code -> ["status", `String "exited"; "exit_code", `Int code]
    | Signaled signal -> ["status", `String "signaled"; "signal", `Int signal]
    | Start_error message -> ["status", `String "start_error"; "error", `String message]
  in
  `Assoc (["name", `String stage.name;
           "stderr_file", json_string_option stage.log] @ details)

let () =
  (* Reserve standard descriptors even when the caller closed one of them. *)
  let reserve_standard fd flags =
    try ignore (Unix.fstat fd) with
    | Unix.Unix_error (Unix.EBADF, _, _) ->
        let replacement = Unix.openfile "/dev/null" flags 0 in
        if replacement <> fd then begin
          Unix.dup2 ~cloexec:false replacement fd;
          Unix.close replacement
        end
  in
  let stages = ref [||] in
  let error =
    try
      reserve_standard Unix.stdin [Unix.O_RDONLY];
      reserve_standard Unix.stdout [Unix.O_WRONLY];
      reserve_standard Unix.stderr [Unix.O_WRONLY];
      if Array.length Sys.argv <> 2 then fail "Usage: text_pipeline CONFIG.json";
      let config = parse Sys.argv.(1) in
      stages := config.stages;
      run config
    with exn -> Some (Printexc.to_string exn)
  in
  let success = error = None && Array.length !stages > 0 &&
    Array.for_all (fun stage -> stage.outcome = Exited 0) !stages in
  let report = `Assoc [
    "success", `Bool success;
    "error", json_string_option error;
    "stages", `List (Array.to_list (Array.map stage_json !stages))
  ] in
  (try
     Yojson.Basic.to_channel stdout report;
     output_char stdout '\n';
     flush stdout
   with _ -> exit 1);
  exit (if success then 0 else 1)
