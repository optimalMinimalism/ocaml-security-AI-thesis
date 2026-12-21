type report = {
  index_json : Yojson.Safe.t;
  index_path : string;
  status : Unix.process_status;
  stdout : string;
  stderr : string;
  archive_path : string;
  published : bool;
}

let unlink_noerr path = try Unix.unlink path with Unix.Unix_error _ -> ()

let read_file path =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
      really_input_string ic (in_channel_length ic))

let validate_file cwd path =
  if path = "" || not (Filename.is_relative path) then
    invalid_arg ("expected a nonempty relative path: " ^ path);
  let parts = String.split_on_char '/' path in
  if List.exists (fun p -> p = "" || p = "." || p = "..") parts then
    invalid_arg ("invalid path component: " ^ path);
  let rec check base = function
    | [] -> assert false
    | [name] ->
        let full = Filename.concat base name in
        let st = Unix.LargeFile.lstat full in
        if st.Unix.LargeFile.st_kind <> Unix.S_REG then
          invalid_arg ("not a regular file: " ^ path);
        st.Unix.LargeFile.st_size
    | name :: rest ->
        let next = Filename.concat base name in
        if (Unix.lstat next).Unix.st_kind <> Unix.S_DIR then
          invalid_arg ("not a directory or is a symlink: " ^ next);
        check next rest
  in
  check cwd parts

let make_temp dir prefix suffix =
  let path, oc = Filename.open_temp_file ~temp_dir:dir prefix suffix in
  close_out oc;
  path

let wait pid =
  let rec loop () =
    try snd (Unix.waitpid [] pid)
    with Unix.Unix_error (Unix.EINTR, _, _) -> loop ()
  in
  loop ()

let create ~cwd ~files ~tar ~destination =
  let cwd = if Filename.is_relative cwd then Filename.concat (Sys.getcwd ()) cwd else cwd in
  let destination =
    if Filename.is_relative destination then Filename.concat (Sys.getcwd ()) destination
    else destination
  in
  let entries =
    List.map (fun path ->
        let size = validate_file cwd path in
        `Assoc ["path", `String path; "size", `Intlit (Int64.to_string size)]) files
  in
  (match Unix.lstat destination with
   | _ -> invalid_arg ("destination already exists: " ^ destination)
   | exception Unix.Unix_error (Unix.ENOENT, _, _) -> ());
  let index_json = `Assoc ["files", `List entries] in
  let index_path, index_out = Filename.open_temp_file ~temp_dir:cwd ".delivery-index-" ".json" in
  (try
     Yojson.Safe.to_channel index_out index_json;
     output_char index_out '\n';
     close_out index_out
   with exn -> close_out_noerr index_out; unlink_noerr index_path; raise exn);
  let archive =
    try make_temp (Filename.dirname destination) ".delivery-archive-" ".partial"
    with exn -> unlink_noerr index_path; raise exn
  in
  let stdout_path = ref None and stderr_path = ref None in
  let cleanup_capture () =
    Option.iter unlink_noerr !stdout_path;
    Option.iter unlink_noerr !stderr_path
  in
  try
    let out_path = make_temp (Filename.get_temp_dir_name ()) "delivery-stdout-" ".tmp" in
    stdout_path := Some out_path;
    let err_path = make_temp (Filename.get_temp_dir_name ()) "delivery-stderr-" ".tmp" in
    stderr_path := Some err_path;
    let out_fd = Unix.openfile out_path [Unix.O_WRONLY; Unix.O_TRUNC] 0o600 in
    let err_fd =
      try Unix.openfile err_path [Unix.O_WRONLY; Unix.O_TRUNC] 0o600
      with exn -> Unix.close out_fd; raise exn
    in
    let input_fd =
      try Unix.openfile "/dev/null" [Unix.O_RDONLY] 0
      with exn -> Unix.close out_fd; Unix.close err_fd; raise exn
    in
    let args =
      Array.of_list (tar :: "-c" :: "-f" :: archive :: "-C" :: cwd ::
                     List.map (fun p -> "./" ^ p) (files @ [Filename.basename index_path]))
    in
    let pid =
      try Unix.create_process tar args input_fd out_fd err_fd
      with exn ->
        Unix.close input_fd; Unix.close out_fd; Unix.close err_fd; raise exn
    in
    Unix.close input_fd;
    Unix.close out_fd;
    Unix.close err_fd;
    let status = wait pid in
    let stdout = read_file out_path and stderr = read_file err_path in
    cleanup_capture ();
    let published, archive_path =
      match status with
      | Unix.WEXITED 0 ->
          (* A hard link publishes atomically without replacing an existing path. *)
          Unix.link archive destination;
          unlink_noerr archive;
          true, destination
      | Unix.WEXITED _ | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> false, archive
    in
    { index_json; index_path; status; stdout; stderr; archive_path; published }
  with exn ->
    cleanup_capture ();
    (* Keep the index and partial archive for diagnosis after a launch or
       publication failure; their names are reported in the exception. *)
    failwith (Printf.sprintf "archive creation failed: %s; index=%s; partial=%s"
                (Printexc.to_string exn) index_path archive)
