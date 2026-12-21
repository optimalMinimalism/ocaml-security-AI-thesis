type assignment = {
  source : string;
  destination : string;
  destination_index : int;
}

type outcome =
  | Moved of assignment
  | Conflict of assignment
  | Error of assignment * string

type execution = {
  outcomes : outcome list;
  next_index : int;
}

(* Risolve anche una destinazione che non esiste ancora, risalendo fino al
   primo antenato esistente. Per i componenti esistenti segue i collegamenti. *)
let rec canonical_path path =
  try Unix.realpath path with
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then raise (Unix.Unix_error (Unix.ENOENT, "realpath", path));
      let resolved_parent = canonical_path parent in
      let name = Filename.basename path in
      if name = "." then resolved_parent
      else if name = ".." then Filename.dirname resolved_parent
      else Filename.concat resolved_parent name

let validate ~input ~destinations ~start_index =
  let dirs = Array.of_list destinations in
  let count = Array.length dirs in
  if count = 0 then invalid_arg "destinations must not be empty";
  if start_index < 0 || start_index >= count then
    invalid_arg "start_index is outside destinations";
  let input_canonical = Unix.realpath input in
  Array.iter
    (fun dir ->
      if canonical_path dir = input_canonical then
        invalid_arg "a destination is the input directory")
    dirs;
  dirs

let regular_files input =
  let handle = Unix.opendir input in
  Fun.protect
    ~finally:(fun () -> Unix.closedir handle)
    (fun () ->
      let rec read acc =
        match Unix.readdir handle with
        | name ->
            if name = "." || name = ".." then read acc
            else
              let path = Filename.concat input name in
              let stat = Unix.lstat path in
              if stat.Unix.st_kind = Unix.S_REG then read (name :: acc)
              else read acc
        | exception End_of_file -> List.sort String.compare acc
      in
      read [])

let assignment input dirs index name =
  {
    source = Filename.concat input name;
    destination = Filename.concat dirs.(index) name;
    destination_index = index;
  }

let next count index = if index + 1 = count then 0 else index + 1

let preview ~input ~destinations ~start_index =
  let dirs = validate ~input ~destinations ~start_index in
  let count = Array.length dirs in
  let rec plan index = function
    | [] -> []
    | name :: rest ->
        assignment input dirs index name :: plan (next count index) rest
  in
  plan start_index (regular_files input)

let rec ensure_directory path =
  try Unix.mkdir path 0o777 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
        raise (Unix.Unix_error (Unix.ENOTDIR, "mkdir", path))
  | Unix.Unix_error (Unix.ENOENT, _, _) ->
      let parent = Filename.dirname path in
      if parent = path then raise (Unix.Unix_error (Unix.ENOENT, "mkdir", path));
      ensure_directory parent;
      (try Unix.mkdir path 0o777 with
       | Unix.Unix_error (Unix.EEXIST, _, _) ->
           if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
             raise (Unix.Unix_error (Unix.ENOTDIR, "mkdir", path)))

let exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let describe_error = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message error)
  | Sys_error message -> message
  | exn -> Printexc.to_string exn

let execute ~input ~destinations ~start_index =
  let dirs = validate ~input ~destinations ~start_index in
  let names = regular_files input in
  let count = Array.length dirs in
  let rec run index reversed = function
    | [] -> { outcomes = List.rev reversed; next_index = index }
    | name :: rest ->
        let item = assignment input dirs index name in
        let outcome =
          try
            ensure_directory dirs.(index);
            if exists item.destination then Conflict item
            else (Unix.rename item.source item.destination; Moved item)
          with
          | Unix.Unix_error _ as exn -> Error (item, describe_error exn)
          | Sys_error _ as exn -> Error (item, describe_error exn)
        in
        let index = match outcome with Moved _ -> next count index | _ -> index in
        run index (outcome :: reversed) rest
  in
  run start_index [] names
