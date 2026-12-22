type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : float;
}

type error =
  | Not_found of int
  | Conflict of string
  | Not_regular_file of string
  | Invalid_path of string
  | Invalid_catalog of string
  | Id_exhausted
  | Io_error of string

type t = {
  root : string;
  data : string;
  catalog : string;
  mutable next_id : int;
  mutable entries : entry list;
}

exception Trash_error of error

let fail e = raise (Trash_error e)

let protect f =
  try Ok (f ()) with
  | Trash_error e -> Error e
  | Unix.Unix_error (e, op, arg) ->
      Error (Io_error (Printf.sprintf "%s(%s): %s" op arg
                         (Unix.error_message e)))
  | Sys_error s -> Error (Io_error s)
  | Yojson.Json_error s -> Error (Invalid_catalog s)

let absolute path =
  if path = "" then fail (Invalid_path "Percorso vuoto");
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
  else path

let lstat_opt path =
  try Some (Unix.lstat path) with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> None

let rec mkdir_p path =
  match lstat_opt path with
  | Some _ ->
      if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then
        fail (Invalid_path (path ^ ": non è una directory"))
  | None ->
      let parent = Filename.dirname path in
      if parent = path then fail (Invalid_path path);
      mkdir_p parent;
      Unix.mkdir path 0o700

let canonical_leaf path =
  let path = absolute path in
  let name = Filename.basename path in
  if name = "." || name = ".." || name = Filename.dir_sep then
    fail (Invalid_path path);
  Filename.concat (Unix.realpath (Filename.dirname path)) name

let inside root path =
  path = root ||
  let prefix = if root = Filename.dir_sep then root else root ^ Filename.dir_sep in
  String.starts_with ~prefix path

let payload t id = Filename.concat t.data (string_of_int id)

let entry_json e =
  `Assoc ["id", `Int e.id;
          "original_path", `String e.original_path;
          "name", `String e.name;
          "removed_at", `Float e.removed_at]

(* Il file temporaneo viene chiuso e sincronizzato prima della sostituzione. *)
let save t next_id entries =
  let json = `Assoc ["version", `Int 1;
                     "next_id", `Int next_id;
                     "entries", `List (List.map entry_json entries)] in
  let temp, channel =
    Filename.open_temp_file ~temp_dir:t.root ".catalog-" ".json"
  in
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

let invalid message = fail (Invalid_catalog message)

let field key = function
  | `Assoc fields ->
      (match List.filter (fun (k, _) -> k = key) fields with
       | [(_, value)] -> value
       | _ -> invalid ("Campo assente o duplicato: " ^ key))
  | _ -> invalid "Oggetto JSON atteso"

let integer = function
  | `Int n -> n
  | _ -> invalid "Intero atteso"

let string = function
  | `String s -> s
  | _ -> invalid "Stringa attesa"

let timestamp = function
  | `Float f when Float.is_finite f -> f
  | `Int n -> float_of_int n
  | _ -> invalid "Data di rimozione non valida"

let decode_entry json =
  let id = integer (field "id" json) in
  let original_path = string (field "original_path" json) in
  let name = string (field "name" json) in
  let removed_at = timestamp (field "removed_at" json) in
  if id <= 0 || original_path = "" || Filename.is_relative original_path
     || name = "" || name <> Filename.basename original_path then
    invalid "Metadati della voce non validi";
  { id; original_path; name; removed_at }

let open_trash directory = protect (fun () ->
  let directory = absolute directory in
  mkdir_p directory;
  let root = Unix.realpath directory in
  let data = Filename.concat root "files" in
  mkdir_p data;
  (* Evita che la directory dei payload sia un link verso un altro luogo. *)
  if (Unix.lstat data).Unix.st_kind <> Unix.S_DIR then
    fail (Invalid_path data);
  let catalog = Filename.concat root "catalog.json" in
  let t = { root; data; catalog; next_id = 1; entries = [] } in
  (match lstat_opt catalog with
   | None ->
       if Array.length (Sys.readdir data) <> 0 then
         invalid "Catalogo assente ma directory dei file non vuota";
       save t 1 []
   | Some st ->
       if st.Unix.st_kind <> Unix.S_REG then invalid "Catalogo non regolare";
       let json = Yojson.Basic.from_file catalog in
       if integer (field "version" json) <> 1 then
         invalid "Versione del catalogo non supportata";
       let next_id = integer (field "next_id" json) in
       let entries = match field "entries" json with
         | `List values -> List.map decode_entry values
         | _ -> invalid "Elenco delle voci atteso"
       in
       let entries = List.sort (fun a b -> Int.compare a.id b.id) entries in
       if next_id <= 0 then invalid "Contatore non valido";
       let previous = ref 0 in
       List.iter (fun e ->
         if e.id <= !previous || e.id >= next_id then
           invalid "Identificatori duplicati o contatore incoerente";
         previous := e.id;
         if inside root e.original_path then
           invalid "Percorso originale interno al cestino";
         match lstat_opt (payload t e.id) with
         | Some st when st.Unix.st_kind = Unix.S_REG -> ()
         | _ -> invalid ("File mancante o non regolare: " ^ string_of_int e.id)
       ) entries;
       let expected = Hashtbl.create (List.length entries) in
       List.iter (fun e -> Hashtbl.add expected (string_of_int e.id) ()) entries;
       Array.iter (fun name ->
         if not (Hashtbl.mem expected name) then
           invalid ("File senza voce di catalogo: " ^ name)
       ) (Sys.readdir data);
       t.next_id <- next_id;
       t.entries <- entries);
  t)

let list t = List.sort (fun a b -> Int.compare a.id b.id) t.entries

let find t id =
  match List.find_opt (fun e -> e.id = id) t.entries with
  | Some e -> e
  | None -> fail (Not_found id)

let without t id = List.filter (fun e -> e.id <> id) t.entries

(* Il rollback conserva il catalogo precedente se il commit fallisce. *)
let move_and_commit t ~source ~target ~entries =
  Unix.rename source target;
  try
    save t t.next_id entries;
    t.entries <- entries
  with commit_error ->
    (try Unix.rename target source with rollback_error ->
       fail (Io_error
         (Printf.sprintf "Commit fallito (%s); rollback fallito (%s)"
            (Printexc.to_string commit_error)
            (Printexc.to_string rollback_error))));
    raise commit_error

let remove t path = protect (fun () ->
  let source = canonical_leaf path in
  if inside t.root source then fail (Invalid_path source);
  let st = Unix.lstat source in
  if st.Unix.st_kind <> Unix.S_REG then fail (Not_regular_file source);
  if t.next_id = max_int then fail Id_exhausted;
  let id = t.next_id in
  let target = payload t id in
  if lstat_opt target <> None then fail (Conflict target);
  (* Prenotazione persistente: questo numero non verrà più assegnato. *)
  save t (id + 1) t.entries;
  t.next_id <- id + 1;
  let entry = { id; original_path = source; name = Filename.basename source;
                removed_at = Unix.gettimeofday () } in
  move_and_commit t ~source ~target ~entries:(t.entries @ [entry]);
  id)

let restore t ?destination id = protect (fun () ->
  let entry = find t id in
  let requested = match destination with
    | Some path -> absolute path
    | None -> entry.original_path
  in
  let name = Filename.basename requested in
  if name = "." || name = ".." || name = Filename.dir_sep then
    fail (Invalid_path requested);
  (* Verifica anche il primo antenato esistente prima di creare directory. *)
  let rec existing_ancestor path =
    match lstat_opt path with
    | Some _ -> Unix.realpath path
    | None -> existing_ancestor (Filename.dirname path)
  in
  if inside t.root (existing_ancestor (Filename.dirname requested)) then
    fail (Invalid_path requested);
  mkdir_p (Filename.dirname requested);
  let target = canonical_leaf requested in
  if inside t.root target then fail (Invalid_path target);
  if lstat_opt target <> None then fail (Conflict target);
  move_and_commit t ~source:(payload t id) ~target ~entries:(without t id);
  target)

let purge t id = protect (fun () ->
  ignore (find t id);
  let source = payload t id in
  let entries = without t id in
  (* Rimuove prima dal catalogo; in caso di unlink fallito lo ripristina. *)
  save t t.next_id entries;
  (try Unix.unlink source with unlink_error ->
     (try save t t.next_id t.entries with rollback_error ->
        fail (Io_error
          (Printf.sprintf "Eliminazione fallita (%s); rollback fallito (%s)"
             (Printexc.to_string unlink_error)
             (Printexc.to_string rollback_error))));
     raise unlink_error);
  t.entries <- entries)
