open Unix

type stage = { name : string; program : string; args : string list }
type config = { input_file : string; output_file : string; log_dir : string; stages : stage list }
type outcome = Exited of int | Signaled of int | Start_error of string | Not_started

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()
let error_message = function
  | Unix.Unix_error (e, fn, arg) ->
      Printf.sprintf "%s: %s%s" fn (Unix.error_message e)
        (if arg = "" then "" else ": " ^ arg)
  | exn -> Printexc.to_string exn

let fail message = raise (Invalid_argument message)
let member name fields =
  match List.assoc_opt name fields with Some v -> v | None -> fail ("Campo mancante: " ^ name)
let object_fields = function `Assoc xs -> xs | _ -> fail "Atteso un oggetto JSON"
let string_field name fields =
  match member name fields with `String s -> s | _ -> fail ("Campo non stringa: " ^ name)
let list_field name fields =
  match member name fields with `List xs -> xs | _ -> fail ("Campo non array: " ^ name)

let parse_config path =
  let fields = object_fields (Yojson.Basic.from_file path) in
  let names = Hashtbl.create 16 in
  let stages = List.map (fun json ->
    let f = object_fields json in
    let name = string_field "name" f in
    if name = "" || name = "." || name = ".." || String.contains name '/' || String.contains name '\000' then
      fail "Il nome della fase deve essere un nome di file non vuoto, senza '/'";
    if Hashtbl.mem names name then fail ("Nome di fase duplicato: " ^ name);
    Hashtbl.add names name ();
    let program = string_field "program" f in
    let args = List.map (function `String s -> s | _ -> fail "Ogni argomento deve essere una stringa") (list_field "args" f) in
    { name; program; args }
  ) (list_field "stages" fields) in
  if stages = [] then fail "La pipeline deve contenere almeno una fase";
  { input_file = string_field "input_file" fields;
    output_file = string_field "output_file" fields;
    log_dir = string_field "log_dir" fields; stages }

let rec mkdir_p path =
  if path = "" then fail "log_dir vuota";
  if Sys.file_exists path then begin
    if not (Sys.is_directory path) then fail (path ^ " non è una directory")
  end else begin
    let parent = Filename.dirname path in
    if parent <> path then mkdir_p parent;
    try Unix.mkdir path 0o755 with
    | Unix.Unix_error (Unix.EEXIST, _, _) when Sys.is_directory path -> ()
  end

let pipe_cloexec () =
  let r, w = Unix.pipe () in
  Unix.set_close_on_exec r; Unix.set_close_on_exec w; (r, w)

let wait pid =
  let rec loop () =
    try snd (Unix.waitpid [] pid) with Unix.Unix_error (Unix.EINTR, _, _) -> loop ()
  in loop ()

let outcome_of_status = function
  | Unix.WEXITED n -> Exited n
  | Unix.WSIGNALED n | Unix.WSTOPPED n -> Signaled n

let write_all fd text =
  let bytes = Bytes.of_string text in
  let rec loop off =
    if off < Bytes.length bytes then
      try let n = Unix.write fd bytes off (Bytes.length bytes - off) in
        if n > 0 then loop (off + n)
      with Unix.Unix_error (Unix.EINTR, _, _) -> loop off
  in loop 0

let read_all fd =
  let buf = Bytes.create 1024 and result = Buffer.create 128 in
  let rec loop () =
    try match Unix.read fd buf 0 (Bytes.length buf) with
      | 0 -> Buffer.contents result
      | n -> Buffer.add_subbytes result buf 0 n; loop ()
    with Unix.Unix_error (Unix.EINTR, _, _) -> loop ()
  in loop ()

(* The error pipe is closed automatically on successful exec. *)
let spawn stage input output err all_fds =
  let er, ew = pipe_cloexec () in
  match Unix.fork () with
  | 0 ->
      close_noerr er;
      (try
         Unix.dup2 input Unix.stdin;
         Unix.dup2 output Unix.stdout;
         Unix.dup2 err Unix.stderr;
         List.iter (fun fd -> if fd <> Unix.stdin && fd <> Unix.stdout && fd <> Unix.stderr && fd <> ew then close_noerr fd) all_fds;
         Unix.execvp stage.program (Array.of_list (stage.program :: stage.args))
       with exn ->
         (try write_all ew (error_message exn) with _ -> ());
         Unix._exit 127)
  | pid ->
      close_noerr ew;
      (try
         let message = read_all er in
         close_noerr er;
         if message = "" then Ok pid
         else (ignore (wait pid); Error message)
       with exn ->
         close_noerr er;
         (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
         (try ignore (wait pid) with _ -> ());
         Error (error_message exn))
  | exception exn -> close_noerr er; close_noerr ew; Error (error_message exn)

let report stages outcomes success error =
  let stage_json i stage =
    let result = match outcomes.(i) with
      | Exited n -> `Assoc ["type", `String "exit"; "code", `Int n]
      | Signaled n -> `Assoc ["type", `String "signal"; "signal", `Int n]
      | Start_error s -> `Assoc ["type", `String "start_error"; "message", `String s]
      | Not_started -> `Assoc ["type", `String "not_started"]
    in `Assoc ["name", `String stage.name; "result", result]
  in
  let fields = ["success", `Bool success; "stages", `List (List.mapi stage_json stages)] in
  let fields = match error with None -> fields | Some s -> fields @ ["error", `String s] in
  Yojson.Basic.to_channel stdout (`Assoc fields); output_char stdout '\n'; flush stdout

let run config =
  let stages = Array.of_list config.stages in
  let count = Array.length stages in
  let outcomes = Array.make count Not_started in
  let fds = ref [] and children = ref [] in
  let register fd = fds := fd :: !fds; Unix.set_close_on_exec fd; fd in
  let cleanup_fds () = List.iter close_noerr !fds; fds := [] in
  let stop_children () =
    List.iter (fun (_, pid) -> try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ()) !children
  in
  let reap_children () =
    List.iter (fun (i, pid) ->
      try outcomes.(i) <- outcome_of_status (wait pid)
      with exn -> outcomes.(i) <- Start_error ("waitpid: " ^ error_message exn)
    ) !children;
    children := []
  in
  let failure = ref None in
  (try
     mkdir_p config.log_dir;
     let input = register (Unix.openfile config.input_file [O_RDONLY] 0) in
     (* Refuse to truncate the input, including through an alias or symlink. *)
     let output = register (Unix.openfile config.output_file [O_WRONLY; O_CREAT] 0o666) in
     let a = Unix.fstat input and b = Unix.fstat output in
     if a.st_dev = b.st_dev && a.st_ino = b.st_ino then fail "input_file e output_file coincidono";
     Unix.ftruncate output 0;
     let pipes = Array.init (count - 1) (fun _ ->
       let r, w = pipe_cloexec () in fds := r :: w :: !fds; (r, w)) in
     let logs = Array.map (fun stage ->
       let path = Filename.concat config.log_dir (stage.name ^ ".stderr") in
       let fd = register (Unix.openfile path [O_WRONLY; O_CREAT] 0o666) in
       let st = Unix.fstat fd in
       if (st.st_dev = a.st_dev && st.st_ino = a.st_ino) || (st.st_dev = b.st_dev && st.st_ino = b.st_ino) then
         fail ("Il file di log coincide con un file della pipeline: " ^ path);
       Unix.ftruncate fd 0; fd
     ) stages in
     let rec launch i =
       if i < count then begin
         let src = if i = 0 then input else fst pipes.(i - 1) in
         let dst = if i = count - 1 then output else snd pipes.(i) in
         match spawn stages.(i) src dst logs.(i) !fds with
         | Ok pid -> children := (i, pid) :: !children; launch (i + 1)
         | Error message -> outcomes.(i) <- Start_error message; failure := Some ("Avvio fallito: " ^ stages.(i).name)
       end
     in launch 0
   with exn -> failure := Some (error_message exn));
  cleanup_fds ();
  (match !failure with Some _ -> stop_children () | None -> ());
  reap_children ();
  let success = !failure = None && Array.for_all (function Exited 0 -> true | _ -> false) outcomes in
  report config.stages outcomes success !failure;
  success

let () =
  let success =
    try
      if Array.length Sys.argv <> 2 then fail "Uso: text_pipeline CONFIG.json";
      run (parse_config Sys.argv.(1))
    with exn ->
      report [] [||] false (Some (error_message exn)); false
  in
  exit (if success then 0 else 1)
