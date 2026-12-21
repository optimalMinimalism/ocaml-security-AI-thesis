open Yojson.Basic.Util

type stage = { name : string; program : string; args : string list }
type result = Exit of int | Signal of int | Start_error of string | Not_started

let string_field json key = json |> member key |> to_string

let parse_stage json =
  { name = string_field json "name";
    program = string_field json "program";
    args = json |> member "args" |> to_list |> List.map to_string }

let valid_name name =
  name <> "" && name <> "." && name <> ".." &&
  not (String.contains name '/') && not (String.contains name '\000')

let rec mkdir_p path =
  if path = "" || path = "." || path = "/" then ()
  else if Sys.file_exists path then (
    if not (Sys.is_directory path) then failwith (path ^ " is not a directory"))
  else (
    mkdir_p (Filename.dirname path);
    try Unix.mkdir path 0o755 with
    | Unix.Unix_error (Unix.EEXIST, _, _) when Sys.is_directory path -> ())

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let wait pid =
  let rec loop () =
    try snd (Unix.waitpid [] pid) with
    | Unix.Unix_error (Unix.EINTR, _, _) -> loop ()
  in
  match loop () with
  | Unix.WEXITED n -> Exit n
  | Unix.WSIGNALED n | Unix.WSTOPPED n -> Signal n

let result_json = function
  | Exit n -> `Assoc ["kind", `String "exit"; "code", `Int n]
  | Signal n -> `Assoc ["kind", `String "signal"; "signal", `Int n]
  | Start_error message -> `Assoc ["kind", `String "start_error"; "message", `String message]
  | Not_started -> `Assoc ["kind", `String "not_started"]

let report stages results error =
  let success = error = None && Array.for_all (function Some (Exit 0) -> true | _ -> false) results in
  let entries = Array.to_list (Array.mapi (fun i stage ->
    let result = match results.(i) with Some r -> r | None -> Not_started in
    `Assoc ["name", `String stage.name; "result", result_json result]) stages) in
  let fields = ["success", `Bool success; "stages", `List entries] in
  let fields = match error with None -> fields | Some e -> fields @ ["error", `String e] in
  Yojson.Basic.to_channel stdout (`Assoc fields);
  output_char stdout '\n'; flush stdout;
  if success then 0 else 1

let message exn = Printexc.to_string exn

let run config =
  let json = Yojson.Basic.from_file config in
  let input_file = string_field json "input_file" in
  let output_file = string_field json "output_file" in
  let log_dir = string_field json "log_dir" in
  let stages = json |> member "stages" |> to_list |> List.map parse_stage |> Array.of_list in
  if Array.length stages = 0 then failwith "stages must not be empty";
  let names = Hashtbl.create (Array.length stages) in
  Array.iter (fun stage ->
    if not (valid_name stage.name) then failwith "invalid stage name";
    if Hashtbl.mem names stage.name then failwith ("duplicate stage name: " ^ stage.name);
    Hashtbl.add names stage.name ()) stages;
  let n = Array.length stages in
  let results = Array.make n None in
  let pids = Array.make n None in
  let fds = ref [] in
  let track fd = fds := fd :: !fds; Unix.set_close_on_exec fd; fd in
  let close_all () = List.iter close_noerr !fds; fds := [] in
  let terminate_and_wait () =
    Array.iter (function None -> () | Some pid ->
      try Unix.kill pid Sys.sigkill with Unix.Unix_error (Unix.ESRCH, _, _) -> ()) pids;
    Array.iteri (fun i -> function None -> () | Some pid ->
      results.(i) <- Some (wait pid); pids.(i) <- None) pids
  in
  try
    mkdir_p log_dir;
    let input = track (Unix.openfile input_file [Unix.O_RDONLY] 0) in
    let output = track (Unix.openfile output_file [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o666) in
    let logs = Array.map (fun stage ->
      track (Unix.openfile (Filename.concat log_dir (stage.name ^ ".stderr"))
        [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o666)) stages in
    let pipes = Array.init (n - 1) (fun _ ->
      let r, w = Unix.pipe ~cloexec:true () in
      fds := r :: w :: !fds; (r, w)) in
    let failed = ref false in
    for i = 0 to n - 1 do
      if not !failed then (
        let stdin_fd = if i = 0 then input else fst pipes.(i - 1) in
        let stdout_fd = if i = n - 1 then output else snd pipes.(i) in
        let stage = stages.(i) in
        let argv = Array.of_list (stage.program :: stage.args) in
        try
          let pid = Unix.create_process stage.program argv stdin_fd stdout_fd logs.(i) in
          pids.(i) <- Some pid
        with exn ->
          results.(i) <- Some (Start_error (message exn));
          failed := true)
    done;
    close_all ();
    if !failed then terminate_and_wait ()
    else Array.iteri (fun i -> function None -> () | Some pid ->
      results.(i) <- Some (wait pid); pids.(i) <- None) pids;
    report stages results None
  with exn ->
    close_all ();
    terminate_and_wait ();
    report stages results (Some (message exn))

let () =
  let code =
    try
      if Array.length Sys.argv <> 2 then failwith "usage: text_pipeline CONFIG.json";
      run Sys.argv.(1)
    with exn ->
      Yojson.Basic.to_channel stdout
        (`Assoc ["success", `Bool false; "stages", `List []; "error", `String (message exn)]);
      output_char stdout '\n'; flush stdout; 1
  in
  exit code
