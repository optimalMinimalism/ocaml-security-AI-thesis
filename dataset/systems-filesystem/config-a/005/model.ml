type state = Pending | Running | Paused | Failed | Completed | Cancelled

type job = {
  id : string;
  sources : string list;
  dependencies : string list;
  state : state;
  sizes : int64 list;
  last_error : string option;
}

type t = job list
exception Error of string
let error s = raise (Error s)

let state_name = function
  | Pending -> "pending" | Running -> "running" | Paused -> "paused"
  | Failed -> "failed" | Completed -> "completed" | Cancelled -> "cancelled"

let state_of_string = function
  | "pending" -> Pending | "running" -> Running | "paused" -> Paused
  | "failed" -> Failed | "completed" -> Completed | "cancelled" -> Cancelled
  | _ -> error "Stato persistente non valido"

let copy_name index = Printf.sprintf "%06d" (index + 1)
let find q id =
  match List.find_opt (fun j -> j.id = id) q with
  | Some j -> j
  | None -> error ("ID inesistente: " ^ id)

let replace q job = List.map (fun j -> if j.id = job.id then job else j) q
let valid_id s =
  String.length s > 0 && String.for_all (function
    | 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' -> true | _ -> false) s

let add q id sources dependencies =
  if not (valid_id id) then error "ID non valido";
  if List.exists (fun j -> j.id = id) q then error "ID già registrato";
  if List.length sources > 999999 then error "Troppi sorgenti (massimo 999999)";
  if List.length (List.sort_uniq String.compare dependencies) <> List.length dependencies
  then error "Dipendenze duplicate";
  List.iter (fun dep -> ignore (find q dep)) dependencies;
  List.iter (fun path ->
    if Filename.is_relative path then error ("Percorso non assoluto: " ^ path);
    if (Unix.stat path).Unix.st_kind <> Unix.S_REG
    then error ("Sorgente non regolare: " ^ path)) sources;
  q @ [{ id; sources; dependencies; state = Pending; sizes = []; last_error = None }]

let transition q id action =
  let j = find q id in
  let state, last_error = match action, j.state with
    | "pause", (Pending | Running) -> Paused, j.last_error
    | "resume", Paused -> Pending, j.last_error
    | "retry", Failed -> Pending, None
    | "cancel", (Pending | Running | Paused | Failed) -> Cancelled, j.last_error
    | _ -> error ("Transizione non ammessa: " ^ action ^ " da " ^ state_name j.state)
  in replace q { j with state; last_error }

let ready q j = List.for_all (fun id -> (find q id).state = Completed) j.dependencies
let strings xs = `List (List.map (fun s -> `String s) xs)
let size_json n = `Intlit (Int64.to_string n)
let option_json = function None -> `Null | Some s -> `String s
let job_json j = `Assoc [
  "id", `String j.id; "sources", strings j.sources;
  "dependencies", strings j.dependencies; "state", `String (state_name j.state);
  "sizes", `List (List.map size_json j.sizes); "last_error", option_json j.last_error]
let to_json q = `Assoc ["version", `Int 1; "jobs", `List (List.map job_json q)]

let of_json json =
  let open Yojson.Safe.Util in
  let get k x = member k x in
  if get "version" json <> `Int 1 then error "Versione metadati non supportata";
  let q = get "jobs" json |> to_list |> List.map (fun x ->
    let sizes = get "sizes" x |> to_list |> List.map (function
      | `Int n -> Int64.of_int n | `Intlit s -> Int64.of_string s
      | _ -> error "Dimensione persistente non valida") in
    { id = get "id" x |> to_string;
      sources = get "sources" x |> to_list |> List.map to_string;
      dependencies = get "dependencies" x |> to_list |> List.map to_string;
      state = get "state" x |> to_string |> state_of_string;
      sizes;
      last_error = (match get "last_error" x with
        | `Null -> None | `String s -> Some s | _ -> error "Errore persistente non valido") }) in
  let seen = ref [] in
  let running = ref 0 in
  List.iter (fun j ->
    if not (valid_id j.id) || List.mem j.id !seen then error "ID persistente non valido";
    if List.length j.sources > 999999 || List.exists Filename.is_relative j.sources
    then error "Sorgenti persistenti non valide";
    if List.exists (fun d -> not (List.mem d !seen)) j.dependencies
    then error "Ordine delle dipendenze persistenti non valido";
    if List.length j.sizes > List.length j.sources || List.exists (fun n -> n < 0L) j.sizes
    then error "Progresso persistente non valido";
    if j.state = Completed && List.length j.sizes <> List.length j.sources
    then error "Lavoro completed incompleto";
    if j.state = Running then incr running;
    seen := j.id :: !seen) q;
  if !running > 1 then error "Più lavori running nei metadati";
  q

let total_bytes sizes = List.fold_left (fun sum n ->
  if n > Int64.sub Int64.max_int sum then error "Overflow del totale dei byte";
  Int64.add sum n) 0L sizes

let status_json q j =
  let unfinished = List.filter_map (fun id ->
    let d = find q id in
    if d.state = Completed then None else Some d) j.dependencies in
  let blocked = j.state = Pending &&
    List.exists (fun d -> d.state = Failed || d.state = Cancelled) unfinished in
  `Assoc ["id", `String j.id; "state", `String (state_name j.state);
    "completed_files", `Int (List.length j.sizes);
    "total_files", `Int (List.length j.sources);
    "copied_bytes", size_json (total_bytes j.sizes);
    "last_error", option_json j.last_error;
    "blocked", `Bool blocked;
    "unfinished_dependencies", `List (List.map (fun d ->
      `Assoc ["id", `String d.id; "state", `String (state_name d.state)]) unfinished)]
