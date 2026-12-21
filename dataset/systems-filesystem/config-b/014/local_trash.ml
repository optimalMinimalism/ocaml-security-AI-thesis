type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : string;
}

type error =
  | Not_found of int
  | Conflict of string
  | Invalid_argument of string
  | Storage_error of string

type t = { root : string; objects : string; catalog : string }
type state = { next_id : int; entries : entry list }

exception Error of error

let string_of_error = function
  | Not_found id -> Printf.sprintf "Elemento %d non trovato" id
  | Conflict path -> "Destinazione già esistente: " ^ path
  | Invalid_argument message -> "Argomento non valido: " ^ message
  | Storage_error message -> "Errore di archiviazione: " ^ message

let fail message = raise (Error (Storage_error message))

let protect f =
  try Ok (f ()) with
  | Error e -> Error e
  | Unix.Unix_error (code, fn, arg) ->
      Error (Storage_error (Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message code)))
  | Sys_error message -> Error (Storage_error message)
  | Yojson.Json_error message -> Error (Storage_error ("JSON non valido: " ^ message))
  | Yojson.Basic.Util.Type_error (message, _) -> Error (Storage_error ("Catalogo non valido: " ^ message))
  | End_of_file -> Error (Storage_error "Catalogo incompleto")

let absolute path =
  if path = "" then raise (Error (Invalid_argument "percorso vuoto"));
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path else path

let exists path =
  try ignore (Unix.lstat path); true with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> false

let rec mkdir_p path =
  if path = "" || path = "." || path = Filename.dirname path then ()
  else if exists path then begin
    if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
      fail (path ^ " non è una directory")
  end else begin
    mkdir_p (Filename.dirname path);
    Unix.mkdir path 0o700
  end

let object_path t id = Filename.concat t.objects (string_of_int id)

let entry_to_json e =
  `Assoc [
    ("id", `Int e.id);
    ("original_path", `String e.original_path);
    ("name", `String e.name);
    ("removed_at", `String e.removed_at)
  ]

let entry_of_json json =
  let open Yojson.Basic.Util in
  let e = {
    id = json |> member "id" |> to_int;
    original_path = json |> member "original_path" |> to_string;
    name = json |> member "name" |> to_string;
    removed_at = json |> member "removed_at" |> to_string;
  } in
  if e.id <= 0 || Filename.is_relative e.original_path || e.name = "" then
    fail "metadati della voce non validi";
  e

let load t =
  let open Yojson.Basic.Util in
  let json = Yojson.Basic.from_file t.catalog in
  let next_id = json |> member "next_id" |> to_int in
  let entries = json |> member "entries" |> to_list |> List.map entry_of_json in
  let seen = Hashtbl.create (List.length entries) in
  if next_id <= 0 then fail "contatore non valido";
  List.iter (fun e ->
    if e.id >= next_id || Hashtbl.mem seen e.id then fail "identificatori nel catalogo non validi";
    Hashtbl.add seen e.id ();
    let path = object_path t e.id in
    if not (exists path) || (Unix.lstat path).Unix.st_kind <> Unix.S_REG then
      fail ("file del cestino mancante o non regolare: " ^ path)
  ) entries;
  { next_id; entries }

let save t state =
  let json = `Assoc [
    ("next_id", `Int state.next_id);
    ("entries", `List (List.map entry_to_json state.entries))
  ] in
  let temp, channel = Filename.open_temp_file ~temp_dir:t.root ".catalog-" ".tmp" in
  try
    Yojson.Basic.to_channel channel json;
    output_char channel '\n';
    flush channel;
    Unix.fsync (Unix.descr_of_out_channel channel);
    close_out channel;
    Unix.rename temp t.catalog
  with exn ->
    close_out_noerr channel;
    (try Unix.unlink temp with _ -> ());
    raise exn

let open_trash directory = protect (fun () ->
  let root = absolute directory in
  mkdir_p root;
  let root = Unix.realpath root in
  let t = { root; objects = Filename.concat root "objects"; catalog = Filename.concat root "catalog.json" } in
  mkdir_p t.objects;
  if exists t.catalog then ignore (load t)
  else begin
    if Array.length (Sys.readdir t.objects) <> 0 then
      fail "catalogo mancante con file presenti nel cestino";
    save t { next_id = 1; entries = [] }
  end;
  t)

let timestamp () =
  let tm = Unix.gmtime (Unix.time ()) in
  Printf.sprintf "%04d-%02d-%02dT%02d:%02d:%02dZ"
    (tm.Unix.tm_year + 1900) (tm.Unix.tm_mon + 1) tm.Unix.tm_mday
    tm.Unix.tm_hour tm.Unix.tm_min tm.Unix.tm_sec

let remove t path = protect (fun () ->
  let path = absolute path in
  if (Unix.lstat path).Unix.st_kind <> Unix.S_REG then
    raise (Error (Invalid_argument "il percorso deve indicare un file regolare, non un collegamento simbolico"));
  let parent = Unix.realpath (Filename.dirname path) in
  let original_path = Filename.concat parent (Filename.basename path) in
  let state = load t in
  if state.next_id = max_int then fail "identificatori esauriti";
  let id = state.next_id in
  let target = object_path t id in
  if exists target then fail ("oggetto già presente: " ^ target);
  let entry = { id; original_path; name = Filename.basename original_path; removed_at = timestamp () } in
  (* Persist the increment before moving: even a failed operation never reuses an ID. *)
  save t { state with next_id = id + 1 };
  Unix.rename original_path target;
  (try save t { next_id = id + 1; entries = entry :: state.entries }
   with exn ->
     (try Unix.rename target original_path with _ -> ());
     raise exn);
  id)

let list t = protect (fun () ->
  let state = load t in
  List.sort (fun a b -> Int.compare a.id b.id) state.entries)

let find state id =
  match List.find_opt (fun e -> e.id = id) state.entries with
  | Some entry -> entry
  | None -> raise (Error (Not_found id))

let restore t ?destination id = protect (fun () ->
  let state = load t in
  let entry = find state id in
  let path = match destination with None -> entry.original_path | Some p -> absolute p in
  if exists path then raise (Error (Conflict path));
  mkdir_p (Filename.dirname path);
  let path = Filename.concat (Unix.realpath (Filename.dirname path)) (Filename.basename path) in
  if exists path then raise (Error (Conflict path));
  let source = object_path t id in
  Unix.rename source path;
  (try save t { state with entries = List.filter (fun e -> e.id <> id) state.entries }
   with exn ->
     (try Unix.rename path source with _ -> ());
     raise exn);
  path)

let purge t id = protect (fun () ->
  let state = load t in
  ignore (find state id);
  let source = object_path t id in
  (* Rename out of the object namespace until the catalog update succeeds. *)
  let temp, channel = Filename.open_temp_file ~temp_dir:t.root ".purge-" ".tmp" in
  close_out channel;
  (try Unix.rename source temp with exn -> (try Unix.unlink temp with _ -> ()); raise exn);
  (try save t { state with entries = List.filter (fun e -> e.id <> id) state.entries }
   with exn ->
     (try Unix.rename temp source with _ -> ());
     raise exn);
  Unix.unlink temp)
