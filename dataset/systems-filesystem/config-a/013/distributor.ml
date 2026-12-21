type move = { source : string; destination : string }
type status = Moved | Conflict | Error of string
type outcome = { move : move; status : status }
type execution = { outcomes : outcome list; next_index : int }

let validate ~input ~destinations ~start_index =
  let dirs = Array.of_list destinations in
  let count = Array.length dirs in
  if count = 0 then invalid_arg "destinations must not be empty";
  if start_index < 0 || start_index >= count then
    invalid_arg "start_index is outside destinations";
  let input_stat = Unix.stat input in
  if input_stat.Unix.st_kind <> Unix.S_DIR then
    invalid_arg "input must be a directory";
  Array.iter (fun dir ->
    try
      let stat = Unix.stat dir in
      if stat.Unix.st_dev = input_stat.Unix.st_dev &&
         stat.Unix.st_ino = input_stat.Unix.st_ino then
        invalid_arg "a destination is the input directory"
    with Unix.Unix_error (Unix.ENOENT, _, _) -> ()
  ) dirs;
  dirs

let files input =
  Sys.readdir input
  |> Array.to_list
  |> List.sort String.compare
  |> List.filter (fun name ->
       (Unix.lstat (Filename.concat input name)).Unix.st_kind = Unix.S_REG)

let preview ~input ~destinations ~start_index =
  let dirs = validate ~input ~destinations ~start_index in
  let count = Array.length dirs in
  files input
  |> List.mapi (fun offset name ->
       let index = (start_index + (offset mod count)) mod count in
       { source = Filename.concat input name;
         destination = Filename.concat dirs.(index) name })

let rec ensure_directory path =
  try Unix.mkdir path 0o777 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
        raise (Unix.Unix_error (Unix.ENOTDIR, "mkdir", path))
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then
        raise (Unix.Unix_error (Unix.ENOENT, "mkdir", path));
      ensure_directory parent;
      (try Unix.mkdir path 0o777 with
       | Unix.Unix_error (Unix.EEXIST, _, _) ->
           if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
             raise (Unix.Unix_error (Unix.ENOTDIR, "mkdir", path)))

let destination_exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let execute ~input ~destinations ~start_index =
  let dirs = validate ~input ~destinations ~start_index in
  let count = Array.length dirs in
  let index = ref start_index in
  let outcomes = List.map (fun name ->
    let move = { source = Filename.concat input name;
                 destination = Filename.concat dirs.(!index) name } in
    let status =
      try
        ensure_directory dirs.(!index);
        if destination_exists move.destination then Conflict
        else (Unix.rename move.source move.destination; Moved)
      with
      | Unix.Unix_error (error, operation, path) ->
          Error (Printf.sprintf "%s(%s): %s" operation path (Unix.error_message error))
      | Sys_error message -> Error message
    in
    (match status with Moved -> index := (!index + 1) mod count | _ -> ());
    { move; status }
  ) (files input) in
  { outcomes; next_index = !index }
