type assignment = {
  source : string;
  destination : string;
}

type move_status =
  | Moved
  | Conflict
  | Error of string

type file_result = {
  assignment : assignment;
  status : move_status;
  next_index : int;
}

type execution = {
  outcomes : file_result list;
  next_index : int;
}

let describe_exception = function
  | Unix.Unix_error (code, operation, argument) ->
      Printf.sprintf "%s(%S): %s" operation argument (Unix.error_message code)
  | Sys_error message | Invalid_argument message -> message
  | exn -> Printexc.to_string exn

let protect f =
  try Ok (f ()) with
  | (Unix.Unix_error _ | Sys_error _ | Invalid_argument _) as exn ->
      Error (describe_exception exn)

let absolute path =
  if path = "" then invalid_arg "Un percorso non può essere vuoto";
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
  else path

(* Risolve anche percorsi non ancora esistenti, preservando la risoluzione
   dei link negli antenati esistenti. Non accetta link pendenti. *)
let rec canonical path =
  try Unix.realpath path with
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let existing =
        try ignore (Unix.lstat path); true with
        | Unix.Unix_error (Unix.ENOENT, _, _) -> false
      in
      if existing then invalid_arg ("Collegamento non risolvibile: " ^ path);
      let parent = Filename.dirname path in
      if parent = path then invalid_arg ("Percorso non risolvibile: " ^ path);
      let parent = canonical parent in
      match Filename.basename path with
      | "." -> parent
      | ".." -> Filename.dirname parent
      | name -> Filename.concat parent name

let require_directory path =
  if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
    invalid_arg ("Non è una cartella: " ^ path)

let check_destination path =
  try require_directory path with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> ()

let prepare ~input ~destinations ~start_index =
  let count = List.length destinations in
  if count = 0 then invalid_arg "La lista delle destinazioni è vuota";
  if start_index < 0 || start_index >= count then
    invalid_arg "Indice iniziale fuori intervallo";
  let input = Unix.realpath (absolute input) in
  require_directory input;
  let destinations =
    List.map (fun path -> canonical (absolute path)) destinations
  in
  let seen = Hashtbl.create count in
  List.iter
    (fun path ->
      if path = input then
        invalid_arg "Una destinazione coincide con la cartella di ingresso";
      if Hashtbl.mem seen path then
        invalid_arg ("Destinazione duplicata: " ^ path);
      Hashtbl.add seen path ();
      check_destination path)
    destinations;
  let names = Sys.readdir input |> Array.to_list |> List.sort String.compare in
  let names =
    List.filter
      (fun name ->
        let info = Unix.lstat (Filename.concat input name) in
        info.Unix.st_kind = Unix.S_REG)
      names
  in
  (input, Array.of_list destinations, names)

let advance count index = if index = count - 1 then 0 else index + 1

let assignment input destinations index name =
  { source = Filename.concat input name;
    destination = Filename.concat destinations.(index) name }

let preview ~input ~destinations ~start_index =
  protect (fun () ->
      let input, destinations, names =
        prepare ~input ~destinations ~start_index
      in
      let count = Array.length destinations in
      let _, reversed =
        List.fold_left
          (fun (index, reversed) name ->
            let item = assignment input destinations index name in
            (advance count index, item :: reversed))
          (start_index, []) names
      in
      List.rev reversed)

let rec mkdir_p path =
  match Unix.stat path with
  | info ->
      if info.Unix.st_kind <> Unix.S_DIR then
        invalid_arg ("Non è una cartella: " ^ path)
  | exception Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then invalid_arg ("Impossibile creare: " ^ path);
      mkdir_p parent;
      (try Unix.mkdir path 0o755 with
       | Unix.Unix_error (Unix.EEXIST, _, _) -> require_directory path)

let path_exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let move item =
  try
    mkdir_p (Filename.dirname item.destination);
    if path_exists item.destination then Conflict
    else if (Unix.lstat item.source).Unix.st_kind <> Unix.S_REG then
      Error ("La sorgente non è più un file regolare: " ^ item.source)
    else (
      Unix.rename item.source item.destination;
      Moved)
  with
  | (Unix.Unix_error _ | Sys_error _ | Invalid_argument _) as exn ->
      Error (describe_exception exn)

let execute ~input ~destinations ~start_index =
  match protect (fun () -> prepare ~input ~destinations ~start_index) with
  | Error message -> Error message
  | Ok (input, destinations, names) ->
      let count = Array.length destinations in
      let next_index, reversed =
        List.fold_left
          (fun (index, reversed) name ->
            let item = assignment input destinations index name in
            let status = move item in
            let next_index =
              match status with
              | Moved -> advance count index
              | Conflict | Error _ -> index
            in
            let outcome = { assignment = item; status; next_index } in
            (next_index, outcome :: reversed))
          (start_index, []) names
      in
      Ok { outcomes = List.rev reversed; next_index }
