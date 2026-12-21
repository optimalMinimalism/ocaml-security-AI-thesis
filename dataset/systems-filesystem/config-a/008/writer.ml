type policy = Skip | Overwrite
exception Failed of string * string
let run ~destination policy (prepared : Expand.prepared) =
  let created = ref [] and overwritten = ref [] and skipped = ref [] and dirs = ref [] in
  let json () =
    let paths r = `List (List.rev_map (fun s -> `String s) !r) in
    ["created", paths created; "overwritten", paths overwritten;
     "skipped", paths skipped; "directories_created", paths dirs]
  in
  let action operation f =
    try f () with
    | Unix.Unix_error (e, _, _) -> raise (Failed (operation, Unix.error_message e))
    | Sys_error message -> raise (Failed (operation, message))
  in
  let components path =
    if path = "" || not (Filename.is_relative path) then failwith ("invalid relative path: " ^ path);
    let xs = String.split_on_char '/' path in
    if List.exists (fun x -> x = "" || x = "." || x = "..") xs then failwith ("invalid relative path: " ^ path);
    xs
  in
  let rec ensure_base path =
    match action ("stat " ^ path) (fun () -> try Some (Unix.stat path) with Unix.Unix_error (Unix.ENOENT, _, _) -> None) with
    | Some st when st.Unix.st_kind = Unix.S_DIR -> ()
    | Some _ -> raise (Failed ("mkdir " ^ path, "path exists and is not a directory"))
    | None ->
      let parent = Filename.dirname path in
      if parent <> path then ensure_base parent;
      action ("mkdir " ^ path) (fun () -> Unix.mkdir path 0o777)
  in
  let ensure_relative parts =
    let rec loop full rel = function
      | [] -> ()
      | part :: rest ->
        let full = Filename.concat full part in
        let rel = if rel = "" then part else rel ^ "/" ^ part in
        let existing = action ("lstat " ^ full) (fun () -> try Some (Unix.lstat full) with Unix.Unix_error (Unix.ENOENT, _, _) -> None) in
        (match existing with
         | Some st when st.Unix.st_kind = Unix.S_DIR -> ()
         | Some _ -> raise (Failed ("mkdir " ^ full, "path exists and is not a directory"))
         | None -> action ("mkdir " ^ full) (fun () -> Unix.mkdir full 0o777); dirs := rel :: !dirs);
        loop full rel rest
    in loop destination "" parts
  in
  try
    let directory_parts = List.map components prepared.directories in
    let file_parts = List.map (fun (f : Expand.prepared_file) -> (f, components f.target)) prepared.files in
    ensure_base destination;
    List.iter ensure_relative directory_parts;
    List.iter (fun (f, parts) ->
      let parent = List.rev (List.tl (List.rev parts)) in
      ensure_relative parent;
      let full = Filename.concat destination f.target in
      let exists = action ("lstat " ^ full) (fun () ->
        try let st = Unix.lstat full in
          if st.Unix.st_kind <> Unix.S_REG then raise (Failed ("open " ^ full, "existing target is not a regular file")); true
        with Unix.Unix_error (Unix.ENOENT, _, _) -> false) in
      if exists && policy = Skip then skipped := f.target :: !skipped
      else (
        action ("write " ^ full) (fun () ->
          let flags = [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_NOFOLLOW] in
          let fd = Unix.openfile full flags 0o666 in
          let oc = Unix.out_channel_of_descr fd in
          Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () -> output_string oc f.contents; flush oc));
        if exists then overwritten := f.target :: !overwritten else created := f.target :: !created
      )) file_parts;
    Ok (`Assoc (json ()))
  with
  | Failed (operation, message) -> Error (`Assoc (("error", `String message) :: ("operation", `String operation) :: json ()))
  | Failure message -> Error (`Assoc (("error", `String message) :: ("operation", `String "validate paths") :: json ()))
