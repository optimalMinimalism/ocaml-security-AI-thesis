type stage = { name : string; program : string; args : string list }
type config = {
  input_file : string;
  output_file : string;
  log_dir : string;
  stages : stage array;
}

type outcome =
  | Not_started
  | Running
  | Exited of int
  | Signaled of int
  | Launch_error of string
  | Wait_error of string

let error_text = function
  | Unix.Unix_error (e, fn, arg) ->
      Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message e)
  | exn -> Printexc.to_string exn

let fail message = failwith message

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create 8 in
      List.iter (fun (key, _) ->
        if Hashtbl.mem seen key then fail ("Duplicate JSON key: " ^ key);
        Hashtbl.add seen key ()) fields;
      fields
  | _ -> fail "Expected a JSON object"

let field fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail ("Missing field: " ^ name)

let string = function
  | `String value when not (String.contains value '\000') -> value
  | _ -> fail "Expected a string without NUL characters"

let nonempty_string value =
  let value = string value in
  if value = "" then fail "Expected a nonempty string";
  value

let read_config path =
  let fields = object_fields (Yojson.Safe.from_file path) in
  let stages = match field fields "stages" with
    | `List (_ :: _ as values) ->
        Array.of_list (List.map (fun value ->
          let fields = object_fields value in
          let args = match field fields "args" with
            | `List values -> List.map string values
            | _ -> fail "args must be an array of strings"
          in
          { name = nonempty_string (field fields "name");
            program = nonempty_string (field fields "program"); args }) values)
    | _ -> fail "stages must be a nonempty array"
  in
  let names = Hashtbl.create (Array.length stages) in
  Array.iter (fun stage ->
    if Hashtbl.mem names stage.name then fail ("Duplicate stage name: " ^ stage.name);
    Hashtbl.add names stage.name ()) stages;
  { input_file = nonempty_string (field fields "input_file");
    output_file = nonempty_string (field fields "output_file");
    log_dir = nonempty_string (field fields "log_dir"); stages }

let rec mkdir_p path =
  try
    if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
      fail (path ^ " is not a directory")
  with Unix.Unix_error (Unix.ENOENT, _, _) ->
    let parent = Filename.dirname path in
    if parent <> path then mkdir_p parent;
    (try Unix.mkdir path 0o755 with
     | Unix.Unix_error (Unix.EEXIST, _, _) ->
         if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
           fail (path ^ " is not a directory"))

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let rec read_retry fd bytes offset length =
  try Unix.read fd bytes offset length
  with Unix.Unix_error (Unix.EINTR, _, _) -> read_retry fd bytes offset length

let rec write_all fd bytes offset length =
  if length > 0 then
    let count =
      try Unix.write fd bytes offset length
      with Unix.Unix_error (Unix.EINTR, _, _) -> 0
    in
    write_all fd bytes (offset + count) (length - count)

let read_all fd =
  let buffer = Buffer.create 128 in
  let bytes = Bytes.create 1024 in
  let rec loop () =
    let count = read_retry fd bytes 0 (Bytes.length bytes) in
    if count > 0 then (Buffer.add_subbytes buffer bytes 0 count; loop ())
  in
  loop ();
  Buffer.contents buffer

let rec waitpid pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> waitpid pid

let status_json = function
  | Not_started -> `Assoc ["kind", `String "not_started"]
  | Running -> `Assoc ["kind", `String "internal_error"]
  | Exited code -> `Assoc ["kind", `String "exit"; "code", `Int code]
  | Signaled signal -> `Assoc ["kind", `String "signal"; "signal", `Int signal]
  | Launch_error message ->
      `Assoc ["kind", `String "launch_error"; "message", `String message]
  | Wait_error message ->
      `Assoc ["kind", `String "wait_error"; "message", `String message]

(* Keep standard descriptors allocated, so all owned descriptors are >= 3. *)
let ensure_standard_descriptors () =
  List.iter (fun (target, flags) ->
    try ignore (Unix.fstat target) with
    | Unix.Unix_error (Unix.EBADF, _, _) ->
        let fd = Unix.openfile "/dev/null" flags 0 in
        if fd <> target then (Unix.dup2 fd target; Unix.close fd);
        Unix.clear_close_on_exec target)
    [Unix.stdin, [Unix.O_RDONLY];
     Unix.stdout, [Unix.O_WRONLY];
     Unix.stderr, [Unix.O_WRONLY]]

let run config =
  let count = Array.length config.stages in
  let outcomes = Array.make count Not_started in
  let pids = Array.make count None in
  let logs = Array.init count (fun i ->
    Filename.concat config.log_dir (Printf.sprintf "%03d.stderr" (i + 1))) in
  let owned = ref [] in
  let own fd = owned := fd :: !owned; fd in
  let release fd =
    owned := List.filter ((<>) fd) !owned;
    close_noerr fd
  in
  let close_owned () =
    List.iter close_noerr !owned;
    owned := []
  in
  let open_file path flags permissions =
    own (Unix.openfile path (Unix.O_CLOEXEC :: flags) permissions)
  in
  let pipe () =
    let rd, wr = Unix.pipe ~cloexec:true () in
    ignore (own rd); ignore (own wr);
    rd, wr
  in
  let problem = ref None in
  let abort = ref false in
  (try
     mkdir_p config.log_dir;
     let input = open_file config.input_file [Unix.O_RDONLY] 0 in
     (* Check aliases before truncating any destination. *)
     let opened = ref [Unix.fstat input] in
     let output = open_file config.output_file [Unix.O_WRONLY; Unix.O_CREAT] 0o644 in
     let register_destination fd =
       let st = Unix.fstat fd in
       if st.Unix.st_kind <> Unix.S_REG then fail "Destinations must be regular files";
       if List.exists (fun other ->
         other.Unix.st_dev = st.Unix.st_dev && other.Unix.st_ino = st.Unix.st_ino)
           !opened then fail "Input, output and stderr files must be distinct";
       opened := st :: !opened
     in
     register_destination output;
     let stderr_fds = Array.map (fun path ->
       let fd = open_file path [Unix.O_WRONLY; Unix.O_CREAT] 0o644 in
       register_destination fd;
       fd) logs in
     Unix.ftruncate output 0;
     Array.iter (fun fd -> Unix.ftruncate fd 0) stderr_fds;
     let links = Array.init (count - 1) (fun _ -> pipe ()) in
     Array.iteri (fun i stage ->
       let child_input = if i = 0 then input else fst links.(i - 1) in
       let child_output = if i = count - 1 then output else snd links.(i) in
       try
         (* EOF on this close-on-exec pipe means exec succeeded. *)
         let error_read, error_write = pipe () in
         match Unix.fork () with
         | 0 ->
             (try
                Unix.dup2 child_input Unix.stdin;
                Unix.dup2 child_output Unix.stdout;
                Unix.dup2 stderr_fds.(i) Unix.stderr;
                List.iter (fun fd ->
                  if fd <> error_write then close_noerr fd) !owned;
                let argv = Array.of_list (stage.program :: stage.args) in
                Unix.execvp stage.program argv
              with exn ->
                (try
                   (* Bound the diagnostic; the parent drains it immediately. *)
                   let message = error_text exn in
                   let message = String.sub message 0 (min 4096 (String.length message)) in
                   let bytes = Bytes.of_string message in
                   write_all error_write bytes 0 (Bytes.length bytes)
                 with _ -> ());
                Unix._exit 127)
         | pid ->
             pids.(i) <- Some pid;
             outcomes.(i) <- Running;
             release error_write;
             let message = read_all error_read in
             release error_read;
             if message <> "" then (
               outcomes.(i) <- Launch_error message;
               fail ("Cannot start stage " ^ stage.name ^ ": " ^ message))
       with exn ->
         (match outcomes.(i) with
          | Not_started | Running -> outcomes.(i) <- Launch_error (error_text exn)
          | _ -> ());
         raise exn) config.stages
   with exn ->
     problem := Some (error_text exn);
     abort := true);
  (* Parent must release every pipe end before waiting for EOF in children. *)
  close_owned ();
  if !abort then
    Array.iter (function
      | None -> ()
      | Some pid ->
          (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ())) pids;
  Array.iteri (fun i -> function
    | None -> ()
    | Some pid ->
        try
          let status = waitpid pid in
          (match outcomes.(i) with
           | Launch_error _ -> ()
           | _ -> outcomes.(i) <- (match status with
               | Unix.WEXITED code -> Exited code
               | Unix.WSIGNALED signal -> Signaled signal
               | Unix.WSTOPPED signal -> Signaled signal))
        with exn ->
          let message = error_text exn in
          problem := Some message;
          (match outcomes.(i) with
           | Launch_error _ -> ()
           | _ -> outcomes.(i) <- Wait_error message)) pids;
  let success = !problem = None && Array.for_all ((=) (Exited 0)) outcomes in
  let stages = Array.to_list (Array.mapi (fun i stage ->
    `Assoc ["name", `String stage.name;
            "program", `String stage.program;
            "stderr_file", `String logs.(i);
            "result", status_json outcomes.(i)]) config.stages) in
  success, `Assoc ["success", `Bool success;
                   "error", (match !problem with None -> `Null | Some s -> `String s);
                   "stages", `List stages]

let () =
  let success, report =
    try
      ensure_standard_descriptors ();
      if Array.length Sys.argv <> 2 then fail "Usage: text_pipeline CONFIG.json";
      run (read_config Sys.argv.(1))
    with exn ->
      false, `Assoc ["success", `Bool false;
                     "error", `String (error_text exn);
                     "stages", `List []]
  in
  let code =
    try
      Yojson.Safe.to_channel stdout report;
      output_char stdout '\n';
      flush stdout;
      if success then 0 else 1
    with _ -> 1
  in
  exit code
