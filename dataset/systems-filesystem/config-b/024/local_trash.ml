type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : float;
}

type error =
  | Io_error of string
  | Invalid_catalog of string
  | Invalid_path of string
  | Not_regular_file of string
  | Conflict of string
  | Not_found of int
  | Id_exhausted

type t = {
  root : string;
  mutable next_id : int;
  mutable entries : entry list;
}

exception Error of error

let string_of_error = function
  | Io_error s -> "Errore I/O: " ^ s
  | Invalid_catalog s -> "Catalogo non valido: " ^ s
  | Invalid_path s -> "Percorso non valido: " ^ s
  | Not_regular_file s -> "Non è un file regolare: " ^ s
  | Conflict s -> "La destinazione esiste: " ^ s
  | Not_found id -> Printf.sprintf "Identificatore inesistente: %d" id
  | Id_exhausted -> "Identificatori esauriti"

let protect f =
  try Ok (f ()) with
  | Error e -> Error e
  | Unix.Unix_error (e, fn, arg) ->
      Error (Io_error (Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message e)))
  | Sys_error s -> Error (Io_error s)
  | Invalid_argument s -> Error (Invalid_path s)

let check_path path =
  if path = "" || String.contains path '\000' then
    raise (Error (Invalid_path path))

let absolute path =
  check_path path;
  if Filename.is_relative path then Filename.concat (Unix.getcwd ()) path else path

let stat_opt path =
  try Some (Unix.lstat path) with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> None

let rec mkdir_p path =
  match stat_opt path with
  | Some _ ->
      if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
        raise (Error (Invalid_path (path ^ " non è una directory")))
  | None ->
      let parent = Filename.dirname path in
      if parent = path then raise (Error (Invalid_path path));
      mkdir_p parent;
      Unix.mkdir path 0o700

let canonical_leaf path =
  let path = absolute path in
  Filename.concat (Unix.realpath (Filename.dirname path)) (Filename.basename path)

let is_inside root path =
  let prefix = if root = "/" then "/" else root ^ "/" in
  path = root ||
  (String.length path >= String.length prefix &&
   String.sub path 0 (String.length prefix) = prefix)

let reject_internal t path =
  if is_inside t.root path then
    raise (Error (Invalid_path "Il percorso appartiene al cestino"))

let catalog_path t = Filename.concat t.root "catalog.json"
let payload t id = Filename.concat t.root (Printf.sprintf "%d.data" id)

let entry_json e =
  `Assoc ["id", `Int e.id;
          "original_path", `String e.original_path;
          "name", `String e.name;
          "removed_at", `Float e.removed_at]

(* The temporary file is created in the trash, so replacement is a rename
   within the same filesystem. Memory is updated only after replacement. *)
let save t next_id entries =
  let json = `Assoc ["version", `Int 1;
                     "next_id", `Int next_id;
                     "entries", `List (List.map entry_json entries)] in
  let temp, channel =
    Filename.open_temp_file ~temp_dir:t.root ~mode:[Open_binary]
      ".catalog-" ".tmp"
  in
  (try
     Yojson.Basic.to_channel channel json;
     output_char channel '\n';
     flush channel;
     Unix.fsync (Unix.descr_of_out_channel channel);
     close_out channel;
     Unix.rename temp (catalog_path t)
   with exn ->
     close_out_noerr channel;
     (try Unix.unlink temp with _ -> ());
     raise exn);
  t.next_id <- next_id;
  t.entries <- entries

let bad message = raise (Error (Invalid_catalog message))

let field key = function
  | `Assoc fields ->
      (match List.assoc_opt key fields with
       | Some value -> value
       | None -> bad ("Campo mancante: " ^ key))
  | _ -> bad "Oggetto JSON atteso"

let integer = function `Int n -> n | _ -> bad "Intero atteso"
let text = function `String s -> s | _ -> bad "Stringa attesa"

let parse_entry json =
  let id = integer (field "id" json) in
  let original_path = text (field "original_path" json) in
  let name = text (field "name" json) in
  let removed_at = match field "removed_at" json with
    | `Float f -> f
    | `Int n -> float_of_int n
    | _ -> bad "Data non valida"
  in
  if id <= 0 || original_path = "" || Filename.is_relative original_path ||
     String.contains original_path '\000' ||
     name <> Filename.basename original_path ||
     not (Float.is_finite removed_at) then
    bad "Metadati non validi";
  { id; original_path; name; removed_at }

let open_trash directory = protect (fun () ->
  let directory = absolute directory in
  mkdir_p directory;
  let root = Unix.realpath directory in
  let t = { root; next_id = 1; entries = [] } in
  match stat_opt (catalog_path t) with
  | None -> save t 1 []; t
  | Some st ->
      if st.Unix.st_kind <> Unix.S_REG then bad "catalog.json non è regolare";
      let json =
        try Yojson.Basic.from_file (catalog_path t) with
        | Yojson.Json_error s -> bad s
      in
      if integer (field "version" json) <> 1 then bad "Versione sconosciuta";
      let next_id = integer (field "next_id" json) in
      let entries = match field "entries" json with
        | `List values -> List.map parse_entry values
        | _ -> bad "Elenco atteso"
      in
      let entries = List.sort (fun a b -> compare a.id b.id) entries in
      let rec validate previous = function
        | [] -> ()
        | e :: rest ->
            if e.id <= previous || e.id >= next_id then
              bad "Identificatori duplicati o contatore non valido";
            reject_internal t e.original_path;
            (match stat_opt (payload t e.id) with
             | Some st when st.Unix.st_kind = Unix.S_REG -> ()
             | _ -> bad (Printf.sprintf "File mancante o non regolare: %d" e.id));
            validate e.id rest
      in
      if next_id < 1 then bad "Contatore non valido";
      validate 0 entries;
      t.next_id <- next_id;
      t.entries <- entries;
      t)

let list t = List.sort (fun a b -> compare a.id b.id) t.entries

let find t id =
  match List.find_opt (fun e -> e.id = id) t.entries with
  | Some e -> e
  | None -> raise (Error (Not_found id))

let without t id = List.filter (fun e -> e.id <> id) t.entries

(* If committing fails, undo the move. Report rollback failures explicitly,
   rather than pretending that the operation was atomic under I/O failure. *)
let commit_move t ~source ~destination entries =
  Unix.rename source destination;
  try save t t.next_id entries with commit_error ->
    (try Unix.rename destination source with rollback_error ->
       raise (Error (Io_error
         ("Salvataggio fallito: " ^ Printexc.to_string commit_error ^
          "; rollback fallito: " ^ Printexc.to_string rollback_error))));
    raise commit_error

let remove t path = protect (fun () ->
  let original_path = canonical_leaf path in
  reject_internal t original_path;
  if (Unix.lstat original_path).Unix.st_kind <> Unix.S_REG then
    raise (Error (Not_regular_file original_path));
  if t.next_id = max_int then raise (Error Id_exhausted);
  let id = t.next_id in
  let destination = payload t id in
  if stat_opt destination <> None then raise (Error (Conflict destination));
  (* Reserve the number persistently before moving anything. A failed operation
     may leave a gap; an issued identifier is never reused. *)
  save t (id + 1) t.entries;
  let entry = { id; original_path; name = Filename.basename original_path;
                removed_at = Unix.gettimeofday () } in
  commit_move t ~source:original_path ~destination (entry :: t.entries);
  id)

let restore t ?destination id = protect (fun () ->
  let entry = find t id in
  let requested = match destination with
    | Some path -> absolute path
    | None -> entry.original_path
  in
  (* Check the requested spelling first: dangling symlinks are conflicts too. *)
  if stat_opt requested <> None then raise (Error (Conflict requested));
  mkdir_p (Filename.dirname requested);
  let destination = canonical_leaf requested in
  reject_internal t destination;
  if stat_opt destination <> None then raise (Error (Conflict destination));
  commit_move t ~source:(payload t id) ~destination (without t id);
  destination)

let purge t id = protect (fun () ->
  ignore (find t id);
  let previous = t.entries in
  (* Commit first so a catalog-write error cannot destroy the payload. If
     unlink fails, restore the catalog while the payload is still present. *)
  save t t.next_id (without t id);
  try Unix.unlink (payload t id) with unlink_error ->
    (try save t t.next_id previous with rollback_error ->
       raise (Error (Io_error
         ("Eliminazione fallita: " ^ Printexc.to_string unlink_error ^
          "; rollback catalogo fallito: " ^ Printexc.to_string rollback_error))));
    raise unlink_error)
