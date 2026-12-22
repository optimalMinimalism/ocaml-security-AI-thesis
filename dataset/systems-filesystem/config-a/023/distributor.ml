type assignment = {
  source : string;
  destination : string;
  destination_index : int;
}

type filesystem_error = {
  code : Unix.error;
  operation : string;
  argument : string;
}

type outcome =
  | Moved
  | Conflict
  | Error of filesystem_error

type file_result = {
  assignment : assignment;
  outcome : outcome;
  next_index : int;
}

type execution = {
  results : file_result list;
  next_index : int;
}

(* Risolve anche destinazioni ancora inesistenti, preservando la risoluzione
   dei collegamenti simbolici nei prefissi esistenti. *)
let rec canonical_path path =
  try Unix.realpath path with
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then
        raise (Unix.Unix_error (Unix.ENOENT, "realpath", path));
      let parent = canonical_path parent in
      match Filename.basename path with
      | "." -> parent
      | ".." -> Filename.dirname parent
      | name -> Filename.concat parent name

let require_directory path =
  if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
    raise (Unix.Unix_error (Unix.ENOTDIR, "stat", path))

let prepare ~input_dir ~destinations ~start_index =
  if destinations = [] then
    invalid_arg "Distributor: la lista delle destinazioni è vuota";
  let count = List.length destinations in
  if start_index < 0 || start_index >= count then
    invalid_arg "Distributor: indice iniziale fuori intervallo";
  if input_dir = "" || List.exists (( = ) "") destinations then
    invalid_arg "Distributor: percorso vuoto";
  let input = Unix.realpath input_dir in
  require_directory input;
  let seen = Hashtbl.create count in
  let targets =
    List.map
      (fun path ->
        let target = canonical_path path in
        if target = input then
          invalid_arg "Distributor: destinazione uguale all'ingresso";
        if Hashtbl.mem seen target then
          invalid_arg "Distributor: destinazioni duplicate";
        Hashtbl.add seen target ();
        target)
      destinations
    |> Array.of_list
  in
  let names =
    Sys.readdir input
    |> Array.to_list
    |> List.filter (fun name ->
           let path = Filename.concat input name in
           (Unix.lstat path).Unix.st_kind = Unix.S_REG)
    |> List.sort String.compare
  in
  (input, targets, names)

let advance targets index =
  if index = Array.length targets - 1 then 0 else index + 1

let assignment input targets index name =
  {
    source = Filename.concat input name;
    destination = Filename.concat targets.(index) name;
    destination_index = index;
  }

let preview ~input_dir ~destinations ~start_index =
  let input, targets, names =
    prepare ~input_dir ~destinations ~start_index
  in
  let _, reversed =
    List.fold_left
      (fun (index, plan) name ->
        let item = assignment input targets index name in
        (advance targets index, item :: plan))
      (start_index, []) names
  in
  List.rev reversed

let exists path =
  try
    ignore (Unix.lstat path);
    true
  with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let rec ensure_directory path =
  try require_directory path with
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then
        raise (Unix.Unix_error (Unix.ENOENT, "mkdir", path));
      ensure_directory parent;
      (try Unix.mkdir path 0o755 with
       | Unix.Unix_error (Unix.EEXIST, _, _) -> require_directory path)

let move item target_dir =
  try
    if exists item.destination then Conflict
    else (
      ensure_directory target_dir;
      if exists item.destination then Conflict
      else (
        Unix.rename item.source item.destination;
        Moved))
  with
  | Unix.Unix_error (code, operation, argument) ->
      Error { code; operation; argument }

let execute ~input_dir ~destinations ~start_index =
  let input, targets, names =
    prepare ~input_dir ~destinations ~start_index
  in
  let next_index, reversed =
    List.fold_left
      (fun (index, results) name ->
        let item = assignment input targets index name in
        let outcome = move item targets.(index) in
        let next_index =
          match outcome with
          | Moved -> advance targets index
          | Conflict | Error _ -> index
        in
        let result = { assignment = item; outcome; next_index } in
        (next_index, result :: results))
      (start_index, []) names
  in
  { results = List.rev reversed; next_index }
