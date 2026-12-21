type error = string
type phase = Idle | Preparing | Ready
type statistics = { id : string option; phase : phase; expected : int; completed : int; errors : (string * string) list; pending : int }
type result = { path : string; line : int; counts : (string * int) list }
type mode = All | Any

type meta = { path : string; size : int; mtime : float }
type occurrence = { file : string; line_no : int; word : string; count : int }
type task_state = Waiting | Done | Failed of string
type task = { meta : meta; state : task_state }
type update = { id : string; tasks : task list; catalog : meta list; index : occurrence list }
type store = { documents : string; catalog : meta list; index : occurrence list; update : update option }

let protect f = try Ok (f ()) with exn -> Error (Printexc.to_string exn)
let field name json = Yojson.Basic.Util.member name json
let str = Yojson.Basic.Util.to_string
let int = Yojson.Basic.Util.to_int
let list = Yojson.Basic.Util.to_list
let float = function `Float x -> x | `Int x -> float_of_int x | _ -> failwith "invalid float"
let meta_json m = `Assoc ["path", `String m.path; "size", `Int m.size; "mtime", `Float m.mtime]
let meta_of j = { path = str (field "path" j); size = int (field "size" j); mtime = float (field "mtime" j) }
let occurrence_json o = `Assoc ["file", `String o.file; "line", `Int o.line_no; "word", `String o.word; "count", `Int o.count]
let occurrence_of j = { file = str (field "file" j); line_no = int (field "line" j); word = str (field "word" j); count = int (field "count" j) }
let task_json t = let state, message = match t.state with Waiting -> "waiting", `Null | Done -> "done", `Null | Failed e -> "error", `String e in `Assoc ["meta", meta_json t.meta; "state", `String state; "message", message]
let task_of j = let state = match str (field "state" j) with "waiting" -> Waiting | "done" -> Done | "error" -> Failed (str (field "message" j)) | _ -> failwith "invalid task state" in { meta = meta_of (field "meta" j); state }
let update_json u = `Assoc ["id", `String u.id; "tasks", `List (List.map task_json u.tasks); "catalog", `List (List.map meta_json u.catalog); "index", `List (List.map occurrence_json u.index)]
let update_of j = { id = str (field "id" j); tasks = List.map task_of (list (field "tasks" j)); catalog = List.map meta_of (list (field "catalog" j)); index = List.map occurrence_of (list (field "index" j)) }
let store_json s = `Assoc ["documents", `String s.documents; "catalog", `List (List.map meta_json s.catalog); "index", `List (List.map occurrence_json s.index); "update", (match s.update with None -> `Null | Some u -> update_json u)]
let store_of j = { documents = str (field "documents" j); catalog = List.map meta_of (list (field "catalog" j)); index = List.map occurrence_of (list (field "index" j)); update = (match field "update" j with `Null -> None | x -> Some (update_of x)) }
let filename archive = Filename.concat archive "archive.json"
let load archive = store_of (Yojson.Basic.from_file (filename archive))
let save archive s =
  let target = filename archive in
  let temp = target ^ ".tmp" in
  let oc = open_out_bin temp in
  (try Yojson.Basic.to_channel oc (store_json s); output_char oc '\n'; close_out oc with e -> close_out_noerr oc; raise e);
  Unix.rename temp target
let stats = function
  | None -> { id = None; phase = Idle; expected = 0; completed = 0; errors = []; pending = 0 }
  | Some u ->
    let completed = List.fold_left (fun n t -> if t.state = Done then n + 1 else n) 0 u.tasks in
    let pending = List.fold_left (fun n t -> if t.state = Waiting then n + 1 else n) 0 u.tasks in
    let errors = List.filter_map (fun t -> match t.state with Failed e -> Some (t.meta.path, e) | _ -> None) u.tasks in
    { id = Some u.id; phase = (if pending = 0 && errors = [] then Ready else Preparing); expected = List.length u.tasks; completed; errors; pending }
let require_update s = match s.update with Some u -> u | None -> failwith "no update is pending"
let is_inside parent child = child = parent || (let prefix = if parent = "/" then "/" else parent ^ "/" in String.length child >= String.length prefix && String.sub child 0 (String.length prefix) = prefix)
let init ~documents ~archive = protect (fun () ->
  let documents = Unix.realpath documents in
  if (Unix.stat documents).Unix.st_kind <> Unix.S_DIR then failwith "documents is not a directory";
  if not (Sys.file_exists archive) then Unix.mkdir archive 0o700;
  let archive = Unix.realpath archive in
  if (Unix.stat archive).Unix.st_kind <> Unix.S_DIR then failwith "archive is not a directory";
  if is_inside documents archive then failwith "archive must be outside documents";
  if Sys.file_exists (filename archive) then failwith "archive already initialized";
  save archive { documents; catalog = []; index = []; update = None })
let scan root =
  let rec walk rel =
    let dir = if rel = "" then root else Filename.concat root rel in
    let dh = Unix.opendir dir in
    let names = Fun.protect ~finally:(fun () -> Unix.closedir dh) (fun () ->
      let rec read acc = match Unix.readdir dh with name -> if name = "." || name = ".." then read acc else read (name :: acc) | exception End_of_file -> acc in read []) in
    List.concat_map (fun name ->
      let path = if rel = "" then name else Filename.concat rel name in
      let st = Unix.lstat (Filename.concat root path) in
      match st.Unix.st_kind with
      | Unix.S_DIR -> walk path
      | Unix.S_REG when Filename.check_suffix name ".txt" -> [{ path; size = st.Unix.st_size; mtime = st.Unix.st_mtime }]
      | _ -> []) names
  in List.sort (fun a b -> String.compare a.path b.path) (walk "")
let begin_update ~archive = protect (fun () ->
  let s = load archive in
  if s.update <> None then failwith "an update is already pending";
  let catalog = scan s.documents in
  let old = Hashtbl.create 32 in List.iter (fun m -> Hashtbl.replace old m.path m) s.catalog;
  let changed m = match Hashtbl.find_opt old m.path with Some x -> x.size <> m.size || x.mtime <> m.mtime | None -> true in
  let tasks = List.filter_map (fun m -> if changed m then Some { meta = m; state = Waiting } else None) catalog in
  let retained = Hashtbl.create 32 in List.iter (fun m -> if not (changed m) then Hashtbl.replace retained m.path ()) catalog;
  let index = List.filter (fun o -> Hashtbl.mem retained o.file) s.index in
  let id = Printf.sprintf "%.0f-%d" (Unix.gettimeofday () *. 1000000.) (Unix.getpid ()) in
  let u = { id; tasks; catalog; index } in save archive { s with update = Some u }; stats (Some u))
let is_word c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
let words text =
  let n = String.length text in
  let rec loop i acc = if i >= n then List.rev acc else if not (is_word text.[i]) then loop (i + 1) acc else let j = ref i in while !j < n && is_word text.[!j] do incr j done; loop !j (String.lowercase_ascii (String.sub text i (!j - i)) :: acc) in loop 0 []
let read_file root path =
  let ic = open_in_bin (Filename.concat root path) in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
    let rec loop line acc = match input_line ic with
      | text -> let counts = Hashtbl.create 16 in List.iter (fun w -> Hashtbl.replace counts w (1 + Option.value ~default:0 (Hashtbl.find_opt counts w))) (words text); let acc = Hashtbl.fold (fun word count acc -> { file = path; line_no = line; word; count } :: acc) counts acc in loop (line + 1) acc
      | exception End_of_file -> acc in loop 1 [])
let step ~archive ~limit = protect (fun () ->
  if limit <= 0 then failwith "step limit must be positive";
  let s = load archive in let u = require_update s in
  let remaining = ref limit and index = ref u.index in
  let tasks = List.map (fun t -> match t.state with
    | Waiting when !remaining > 0 -> decr remaining; (try let entries = read_file s.documents t.meta.path in index := entries @ !index; { t with state = Done } with e -> { t with state = Failed (Printexc.to_string e) })
    | _ -> t) u.tasks in
  let u = { u with tasks; index = !index } in save archive { s with update = Some u }; stats (Some u))
let status ~archive = protect (fun () -> stats (load archive).update)
let retry ~archive = protect (fun () -> let s = load archive in let u = require_update s in let tasks = List.map (fun t -> match t.state with Failed _ -> { t with state = Waiting } | _ -> t) u.tasks in let u = { u with tasks } in save archive { s with update = Some u }; stats (Some u))
let publish ~archive = protect (fun () -> let s = load archive in let u = require_update s in if (stats (Some u)).phase <> Ready then failwith "update is not ready"; save archive { s with catalog = u.catalog; index = u.index; update = None })
let cancel ~archive = protect (fun () -> let s = load archive in ignore (require_update s); save archive { s with update = None })
let search ~archive ~mode ~words:query = protect (fun () ->
  let query = List.concat_map words query |> List.sort_uniq String.compare in
  if query = [] then failwith "search requires at least one word";
  let s = load archive in let rows = Hashtbl.create 32 in
  List.iter (fun o -> if List.mem o.word query then let key = o.file, o.line_no in let previous = Option.value ~default:[] (Hashtbl.find_opt rows key) in Hashtbl.replace rows key ((o.word, o.count) :: previous)) s.index;
  Hashtbl.fold (fun (path, line) found acc ->
    let counts = List.map (fun w -> w, Option.value ~default:0 (List.assoc_opt w found)) query in
    if mode = Any || List.for_all (fun (_, n) -> n > 0) counts then { path; line; counts } :: acc else acc) rows []
  |> List.sort (fun a b -> let c = String.compare a.path b.path in if c <> 0 then c else Int.compare a.line b.line))
