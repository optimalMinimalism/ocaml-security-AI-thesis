type error = string
type stats = { id : string; expected : int; completed : int; failed : int; pending : int }
type state = Inactive | Preparing of stats | Ready of stats
type mode = All | Any
type hit = { path : string; line : int; counts : (string * int) list }

type meta = { path : string; size : int; mtime : float }
type row = { line : int; words : (string * int) list }
type file = { meta : meta; rows : row list }
type job_status = Waiting | Done | Failed of string
type job = { meta : meta; status : job_status }
type update = { id : string; files : file list; jobs : job list }
type db = { documents : string; published : file list; update : update option }

let assoc k xs = List.assoc k xs
let str = function `String s -> s | _ -> failwith "Stringa JSON non valida"
let int = function `Int n -> n | _ -> failwith "Intero JSON non valido"
let float = function `Float f -> f | `Int n -> float_of_int n | _ -> failwith "Numero JSON non valido"
let list = function `List xs -> xs | _ -> failwith "Lista JSON non valida"
let obj = function `Assoc xs -> xs | _ -> failwith "Oggetto JSON non valido"
let field k j = assoc k (obj j)
let json_meta m = `Assoc ["path", `String m.path; "size", `Int m.size; "mtime", `Float m.mtime]
let meta j = { path = str (field "path" j); size = int (field "size" j); mtime = float (field "mtime" j) }
let json_row r = `Assoc ["line", `Int r.line; "words", `Assoc (List.map (fun (w,n) -> w, `Int n) r.words)]
let row j = { line = int (field "line" j); words = List.map (fun (w,n) -> w, int n) (obj (field "words" j)) }
let json_file f = `Assoc ["meta", json_meta f.meta; "rows", `List (List.map json_row f.rows)]
let file j = { meta = meta (field "meta" j); rows = List.map row (list (field "rows" j)) }
let json_job j =
  let status, error = match j.status with Waiting -> "waiting", `Null | Done -> "done", `Null | Failed e -> "failed", `String e in
  `Assoc ["meta", json_meta j.meta; "status", `String status; "error", error]
let job j =
  let status = match str (field "status" j) with
    | "waiting" -> Waiting | "done" -> Done | "failed" -> Failed (str (field "error" j)) | _ -> failwith "Stato file non valido" in
  { meta = meta (field "meta" j); status }
let json_update u = `Assoc ["id", `String u.id; "files", `List (List.map json_file u.files); "jobs", `List (List.map json_job u.jobs)]
let update j = { id = str (field "id" j); files = List.map file (list (field "files" j)); jobs = List.map job (list (field "jobs" j)) }
let json_db d = `Assoc ["version", `Int 1; "documents", `String d.documents; "published", `List (List.map json_file d.published); "update", (match d.update with None -> `Null | Some u -> json_update u)]
let db j =
  if int (field "version" j) <> 1 then failwith "Versione archivio non supportata";
  { documents = str (field "documents" j); published = List.map file (list (field "published" j)); update = (match field "update" j with `Null -> None | x -> Some (update x)) }
let db_path archive = Filename.concat archive "archive.json"
let load archive = db (Yojson.Safe.from_file (db_path archive))
let save archive d =
  let target = db_path archive in
  let tmp = Filename.concat archive "archive.json.tmp" in
  let oc = open_out_bin tmp in
  (try Yojson.Safe.to_channel oc (json_db d); output_char oc '\n'; flush oc; Unix.fsync (Unix.descr_of_out_channel oc); close_out oc
   with e -> close_out_noerr oc; (try Sys.remove tmp with _ -> ()); raise e);
  Unix.rename tmp target
let protect f = try Ok (f ()) with
  | Sys_error s | Failure s -> Error s
  | Unix.Unix_error (e, fn, arg) -> Error (Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message e))
  | Yojson.Json_error s -> Error ("JSON: " ^ s)
  | Not_found -> Error "Campo JSON mancante"
  | e -> Error (Printexc.to_string e)
let require b msg = if not b then failwith msg
let is_inside ~parent path =
  path = parent || (let prefix = if parent = "/" then "/" else parent ^ "/" in
    String.length path >= String.length prefix && String.sub path 0 (String.length prefix) = prefix)
let init ~documents ~archive = protect (fun () ->
  let documents = Unix.realpath documents in
  require ((Unix.stat documents).Unix.st_kind = Unix.S_DIR) "La directory dei documenti non è una directory";
  let archive = if Sys.file_exists archive then Unix.realpath archive else (
    let parent = Unix.realpath (Filename.dirname archive) in
    let path = Filename.concat parent (Filename.basename archive) in
    require (not (is_inside ~parent:documents path)) "L'archivio deve essere esterno ai documenti";
    Unix.mkdir path 0o700; Unix.realpath path) in
  require ((Unix.stat archive).Unix.st_kind = Unix.S_DIR) "L'archivio non è una directory";
  require (not (is_inside ~parent:documents archive)) "L'archivio deve essere esterno ai documenti";
  require (not (Sys.file_exists (db_path archive))) "Archivio già inizializzato";
  save archive { documents; published = []; update = None })
let scan root =
  let rec walk rel =
    let dir = if rel = "" then root else Filename.concat root rel in
    let names = Sys.readdir dir |> Array.to_list |> List.sort String.compare in
    List.concat_map (fun name ->
      let p = if rel = "" then name else Filename.concat rel name in
      let st = Unix.lstat (Filename.concat root p) in
      match st.Unix.st_kind with
      | Unix.S_DIR -> walk p
      | Unix.S_REG when Filename.check_suffix name ".txt" -> [{ path = p; size = st.Unix.st_size; mtime = st.Unix.st_mtime }]
      | _ -> []) names
  in walk ""
let state u =
  let completed = List.length (List.filter (fun j -> j.status = Done) u.jobs) in
  let failed = List.length (List.filter (fun j -> match j.status with Failed _ -> true | _ -> false) u.jobs) in
  let expected = List.length u.jobs in
  let s = { id = u.id; expected; completed; failed; pending = expected - completed - failed } in
  if s.pending = 0 && failed = 0 then Ready s else Preparing s
let status ~archive = protect (fun () -> match (load archive).update with None -> Inactive | Some u -> state u)
let get_update d = match d.update with Some u -> u | None -> failwith "Nessun aggiornamento pendente"
let begin_update ~archive = protect (fun () ->
  let d = load archive in
  require (d.update = None) "Aggiornamento già pendente";
  let metas = scan d.documents in
  let unchanged m = List.find_opt (fun f -> f.meta.path = m.path && f.meta.size = m.size && f.meta.mtime = m.mtime) d.published in
  let files = List.filter_map unchanged metas in
  let jobs = List.filter_map (fun m -> match unchanged m with Some _ -> None | None -> Some { meta = m; status = Waiting }) metas in
  let id = Printf.sprintf "%.0f-%d" (Unix.gettimeofday () *. 1000000.) (Unix.getpid ()) in
  let u = { id; files; jobs } in save archive { d with update = Some u }; state u)
let is_word = function 'a'..'z' | 'A'..'Z' | '0'..'9' -> true | _ -> false
let tokenize s =
  let n = String.length s in
  let rec loop i acc =
    if i >= n then List.rev acc else if not (is_word s.[i]) then loop (i+1) acc else
    let j = ref i in while !j < n && is_word s.[!j] do incr j done;
    loop !j (String.lowercase_ascii (String.sub s i (!j-i)) :: acc)
  in loop 0 []
let count_words s =
  let table = Hashtbl.create 16 in
  List.iter (fun w -> Hashtbl.replace table w (1 + Option.value ~default:0 (Hashtbl.find_opt table w))) (tokenize s);
  Hashtbl.fold (fun w n acc -> (w,n)::acc) table [] |> List.sort compare
let read_file root m =
  let ic = open_in_bin (Filename.concat root m.path) in
  try
    let rec loop line acc = match input_line ic with
      | s -> let words = count_words s in loop (line+1) (if words = [] then acc else { line; words } :: acc)
      | exception End_of_file -> List.rev acc in
    let rows = loop 1 [] in close_in ic; { meta = m; rows }
  with e -> close_in_noerr ic; raise e
let step ~archive ~limit = protect (fun () ->
  require (limit > 0) "Il limite deve essere positivo";
  let d = load archive in let u = get_update d in
  let left = ref limit and files = ref u.files in
  let jobs = List.map (fun j -> match j.status with
    | Waiting when !left > 0 ->
      decr left;
      (match protect (fun () -> read_file d.documents j.meta) with
       | Ok f -> files := f :: !files; { j with status = Done }
       | Error e -> { j with status = Failed e })
    | _ -> j) u.jobs in
  let u = { u with files = !files; jobs } in save archive { d with update = Some u }; state u)
let retry ~archive = protect (fun () ->
  let d = load archive in let u = get_update d in
  let jobs = List.map (fun j -> match j.status with Failed _ -> { j with status = Waiting } | _ -> j) u.jobs in
  let u = { u with jobs } in save archive { d with update = Some u }; state u)
let publish ~archive = protect (fun () ->
  let d = load archive in let u = get_update d in
  (match state u with Ready _ -> () | _ -> failwith "Aggiornamento non pronto: file in attesa o in errore");
  save archive { d with published = u.files; update = None })
let cancel ~archive = protect (fun () ->
  let d = load archive in ignore (get_update d); save archive { d with update = None })
let search ~archive ~mode ~words = protect (fun () ->
  let words = List.concat_map tokenize words |> List.sort_uniq String.compare in
  require (words <> []) "Ricerca senza parole";
  let d = load archive in
  List.concat_map (fun f -> List.filter_map (fun r ->
    let counts = List.map (fun w -> w, Option.value ~default:0 (List.assoc_opt w r.words)) words in
    let matches = match mode with All -> List.for_all (fun (_,n) -> n > 0) counts | Any -> List.exists (fun (_,n) -> n > 0) counts in
    if matches then Some { path = f.meta.path; line = r.line; counts } else None) f.rows) d.published
  |> List.sort (fun a b -> let c = String.compare a.path b.path in if c <> 0 then c else Int.compare a.line b.line))
