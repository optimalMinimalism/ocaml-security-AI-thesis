type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : float;
}

type error =
  | Not_found of int
  | Conflict of string
  | Invalid_input of string
  | Io_error of string
  | Catalog_error of string

type t = { root : string }

type state = { next_id : int; entries : entry list }

exception Trash_error of error

let fail e = raise (Trash_error e)

let protect f =
  try Ok (f ()) with
  | Trash_error e -> Error e
  | Unix.Unix_error (e, op, path) ->
      Error (Io_error (Printf.sprintf "%s: %s: %s" op path (Unix.error_message e)))
  | Sys_error message -> Error (Io_error message)
  | Yojson.Json_error message -> Error (Catalog_error message)
  | Failure message -> Error (Catalog_error message)

let absolute path =
  if path = "" then fail (Invalid_input "Percorso vuoto");
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path else path

let rec mkdir_p path =
  if path <> "" && path <> "." && path <> Filename.dirname path then begin
    mkdir_p (Filename.dirname path);
    try Unix.mkdir path 0o700 with
    | Unix.Unix_error (Unix.EEXIST, _, _) ->
        if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
          fail (Invalid_input (path ^ " non è una directory"))
  end

let exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let catalog t = Filename.concat t.root "catalog.json"
let payload t id = Filename.concat (Filename.concat t.root "files") (string_of_int id)

let entry_json e =
  `Assoc ["id", `Int e.id; "original_path", `String e.original_path;
          "name", `String e.name; "removed_at", `Float e.removed_at]

let state_json s =
  `Assoc ["next_id", `Int s.next_id; "entries", `List (List.map entry_json s.entries)]

let save t state =
  let path = catalog t in
  let temp = path ^ ".tmp" in
  let oc = open_out_bin temp in
  (try
     Yojson.Basic.to_channel oc (state_json state);
     output_char oc '\n';
     close_out oc;
     Unix.rename temp path
   with exn -> close_out_noerr oc; (try Unix.unlink temp with _ -> ()); raise exn)

let read t =
  let open Yojson.Basic.Util in
  try
    let json = Yojson.Basic.from_file (catalog t) in
    let next_id = json |> member "next_id" |> to_int in
    let entries = json |> member "entries" |> to_list |> List.map (fun j ->
      let id = j |> member "id" |> to_int in
      let original_path = j |> member "original_path" |> to_string in
      let name = j |> member "name" |> to_string in
      let removed_at = match j |> member "removed_at" with
        | `Float x -> x | `Int x -> float_of_int x
        | _ -> fail (Catalog_error "Data non valida") in
      if id <= 0 || Filename.is_relative original_path then
        fail (Catalog_error "Voce non valida");
      { id; original_path; name; removed_at }) in
    let ids = List.map (fun e -> e.id) entries in
    if next_id <= 0 || List.exists (fun id -> id >= next_id) ids ||
       List.length ids <> List.length (List.sort_uniq compare ids) then
      fail (Catalog_error "Contatore o identificatori non validi");
    { next_id; entries }
  with Yojson.Basic.Util.Type_error (message, _) -> fail (Catalog_error message)

let open_trash dir = protect (fun () ->
  let root = absolute dir in
  mkdir_p root;
  let root = Unix.realpath root in
  let t = { root } in
  mkdir_p (Filename.concat root "files");
  if not (exists (catalog t)) then save t { next_id = 1; entries = [] };
  ignore (read t);
  t)

let list t = protect (fun () ->
  List.sort (fun a b -> compare a.id b.id) (read t).entries)

let remove t path = protect (fun () ->
  let path = absolute path in
  if (Unix.lstat path).Unix.st_kind <> Unix.S_REG then
    fail (Invalid_input "Il percorso deve indicare un file regolare");
  let original_path = Filename.concat (Unix.realpath (Filename.dirname path)) (Filename.basename path) in
  let state = read t in
  if state.next_id = max_int then fail (Invalid_input "Identificatori esauriti");
  let id = state.next_id in
  let target = payload t id in
  if exists target then fail (Conflict target);
  let entry = { id; original_path; name = Filename.basename original_path; removed_at = Unix.gettimeofday () } in
  (* Persist the counter before moving: even a failed operation never reuses an ID. *)
  save t { state with next_id = id + 1 };
  Unix.rename original_path target;
  (try save t { next_id = id + 1; entries = entry :: state.entries }
   with exn ->
     (try Unix.rename target original_path with _ -> ());
     raise exn);
  id)

let find state id =
  match List.find_opt (fun e -> e.id = id) state.entries with
  | Some e -> e
  | None -> fail (Not_found id)

let restore t ?destination id = protect (fun () ->
  let state = read t in
  let entry = find state id in
  let dest = absolute (match destination with Some p -> p | None -> entry.original_path) in
  mkdir_p (Filename.dirname dest);
  if exists dest then fail (Conflict dest);
  Unix.rename (payload t id) dest;
  (try save t { state with entries = List.filter (fun e -> e.id <> id) state.entries }
   with exn ->
     (try Unix.rename dest (payload t id) with _ -> ());
     raise exn);
  Filename.concat (Unix.realpath (Filename.dirname dest)) (Filename.basename dest))

let purge t id = protect (fun () ->
  let state = read t in
  ignore (find state id);
  let source = payload t id in
  let staged = source ^ ".purge" in
  if exists staged then fail (Conflict staged);
  Unix.rename source staged;
  (try save t { state with entries = List.filter (fun e -> e.id <> id) state.entries }
   with exn -> (try Unix.rename staged source with _ -> ()); raise exn);
  Unix.unlink staged)
