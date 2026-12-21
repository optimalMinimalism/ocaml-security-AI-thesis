type report = {
  index : Yojson.Safe.t;
  index_path : string;
  status : Unix.process_status;
  stdout : string;
  stderr : string;
  archive_path : string option;
  partial_path : string option;
}

let absolute path =
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path else path

let exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let validate_relative path =
  if path = "" || not (Filename.is_relative path) ||
     List.exists (fun component -> component = "..") (String.split_on_char '/' path)
  then invalid_arg ("Invalid relative path: " ^ path)

let read_all path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
    let buffer = Buffer.create 4096 in
    let chunk = Bytes.create 4096 in
    let rec loop () =
      match input channel chunk 0 (Bytes.length chunk) with
      | 0 -> Buffer.contents buffer
      | n -> Buffer.add_subbytes buffer chunk 0 n; loop ()
    in
    loop ())

let remove_if_exists path =
  try Sys.remove path with Sys_error _ -> ()

let wait pid =
  let rec loop () =
    try snd (Unix.waitpid [] pid) with
    | Unix.Unix_error (Unix.EINTR, _, _) -> loop ()
  in
  loop ()

let create ~cwd ~files ~tar ~destination =
  let cwd = absolute cwd in
  let destination = absolute destination in
  if exists destination then invalid_arg "Destination already exists";
  let entries = List.map (fun path ->
    validate_relative path;
    let stat = Unix.stat (Filename.concat cwd path) in
    if stat.Unix.st_kind <> Unix.S_REG then
      invalid_arg ("Not a regular file: " ^ path);
    `Assoc ["path", `String path; "size", `Int stat.Unix.st_size]
  ) files in
  let index = `Assoc ["files", `List entries] in
  let index_path = Filename.temp_file ~temp_dir:cwd ".delivery-index-" ".json" in
  let channel = open_out_bin index_path in
  Fun.protect ~finally:(fun () -> close_out_noerr channel) (fun () ->
    Yojson.Safe.pretty_to_channel channel index;
    output_char channel '\n';
    flush channel);
  let directory = Filename.dirname destination in
  let partial = Filename.temp_file ~temp_dir:directory ".delivery-archive-" ".partial" in
  let stdout_path = Filename.temp_file "delivery-stdout-" ".log" in
  let stderr_path = Filename.temp_file "delivery-stderr-" ".log" in
  Fun.protect ~finally:(fun () ->
    remove_if_exists stdout_path;
    remove_if_exists stderr_path
  ) (fun () ->
    let out_fd = Unix.openfile stdout_path [Unix.O_WRONLY; Unix.O_TRUNC] 0o600 in
    let err_fd =
      try Unix.openfile stderr_path [Unix.O_WRONLY; Unix.O_TRUNC] 0o600
      with exn -> Unix.close out_fd; raise exn
    in
    let members = List.map (fun path -> "./" ^ path) files @
      ["./" ^ Filename.basename index_path] in
    let argv = Array.of_list (tar :: ["-c"; "-f"; partial; "-C"; cwd] @ members) in
    let pid =
      try Unix.create_process tar argv Unix.stdin out_fd err_fd
      with exn -> Unix.close out_fd; Unix.close err_fd; raise exn
    in
    Unix.close out_fd;
    Unix.close err_fd;
    let status = wait pid in
    let stdout = read_all stdout_path in
    let stderr = read_all stderr_path in
    match status with
    | Unix.WEXITED 0 ->
        if exists destination then failwith "Destination appeared during archive creation";
        Unix.link partial destination;
        Unix.unlink partial;
        { index; index_path; status; stdout; stderr;
          archive_path = Some destination; partial_path = None }
    | _ ->
        { index; index_path; status; stdout; stderr;
          archive_path = None; partial_path = if exists partial then Some partial else None }
  )
