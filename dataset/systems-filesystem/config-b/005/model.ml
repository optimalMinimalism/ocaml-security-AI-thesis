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

let state_name = function
  | Pending -> "pending" | Running -> "running" | Paused -> "paused"
  | Failed -> "failed" | Completed -> "completed" | Cancelled -> "cancelled"

let state_of_string = function
  | "pending" -> Pending | "running" -> Running | "paused" -> Paused
  | "failed" -> Failed | "completed" -> Completed | "cancelled" -> Cancelled
  | _ -> failwith "Stato non valido nei metadati"

let valid_id s =
  String.length s > 0 && String.for_all (function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
    | _ -> false) s

let copy_name i = Printf.sprintf "%06d" i
let strings xs = `List (List.map (fun x -> `String x) xs)
let int64_json n = `Intlit (Int64.to_string n)
let error_json = function None -> `Null | Some s -> `String s
let find q id =
  match List.find_opt (fun j -> j.id = id) q with
  | Some j -> j
  | None -> failwith ("ID inesistente: " ^ id)

let replace q job = List.map (fun j -> if j.id = job.id then job else j) q
let ready q j = List.for_all (fun id -> (find q id).state = Completed) j.dependencies

let as_object = function `Assoc xs -> xs | _ -> failwith "Oggetto JSON richiesto"
let field xs k = match List.assoc_opt k xs with
  | Some x -> x | None -> failwith ("Campo mancante: " ^ k)
let as_string = function `String s -> s | _ -> failwith "Stringa JSON richiesta"
let as_list = function `List xs -> xs | _ -> failwith "Array JSON richiesto"
let string_list j = List.map as_string (as_list j)
let as_int64 = function
  | `Int n -> Int64.of_int n
  | `Intlit s -> Int64.of_string s
  | _ -> failwith "Intero richiesto"

let add q json =
  let fields = as_object json in
  let id = as_string (field fields "id") in
  if not (valid_id id) then failwith "ID non valido";
  if List.exists (fun j -> j.id = id) q then failwith "ID gia registrato";
  let sources = string_list (field fields "sources") in
  let dependencies = string_list (field fields "dependencies") in
  if List.length sources > 1_000_000 then failwith "Troppi sorgenti per nomi di sei cifre";
  List.iter (fun path ->
    if Filename.is_relative path then failwith ("Percorso non assoluto: " ^ path);
    if (Unix.lstat path).Unix.st_kind <> Unix.S_REG then
      failwith ("Sorgente non regolare: " ^ path)) sources;
  List.iter (fun dep -> ignore (find q dep)) dependencies;
  q @ [{ id; sources; dependencies; state = Pending; sizes = []; last_error = None }]

let transition q command id =
  let j = find q id in
  let updated = match command, j.state with
    | "pause", (Pending | Running) -> { j with state = Paused }
    | "resume", Paused -> { j with state = Pending }
    | "retry", Failed -> { j with state = Pending; last_error = None }
    | "cancel", (Pending | Running | Paused | Failed) -> { j with state = Cancelled }
    | _ -> failwith ("Transizione non ammessa: " ^ command ^ " da " ^ state_name j.state)
  in
  replace q updated

let status_json q j =
  let waiting = List.filter_map (fun id ->
    let dep = find q id in
    if dep.state = Completed then None else
      Some (`Assoc ["id", `String id; "state", `String (state_name dep.state)])) j.dependencies in
  let blocked = j.state = Pending && List.exists (fun id ->
    match (find q id).state with Failed | Cancelled -> true | _ -> false) j.dependencies in
  `Assoc [
    "id", `String j.id;
    "state", `String (state_name j.state);
    "completed_files", `Int (List.length j.sizes);
    "total_files", `Int (List.length j.sources);
    "bytes_copied", int64_json (List.fold_left Int64.add 0L j.sizes);
    "last_error", error_json j.last_error;
    "dependencies", strings j.dependencies;
    "incomplete_dependencies", `List waiting;
    "blocked", `Bool blocked
  ]

let statuses_json q = `List (List.map (status_json q) q)

let manifest_json j =
  if List.length j.sources <> List.length j.sizes then failwith "Manifesto incompleto";
  let files = List.mapi (fun i (source, size) ->
    `Assoc ["source", `String source; "copy", `String (copy_name i);
            "size", int64_json size]) (List.combine j.sources j.sizes) in
  `Assoc ["id", `String j.id; "dependencies", strings j.dependencies; "files", `List files]

let to_json q =
  `Assoc ["version", `Int 1; "jobs", `List (List.map (fun j ->
    `Assoc ["id", `String j.id; "sources", strings j.sources;
            "dependencies", strings j.dependencies;
            "state", `String (state_name j.state);
            "sizes", `List (List.map int64_json j.sizes);
            "last_error", error_json j.last_error]) q)]

let of_json json =
  let fields = as_object json in
  if field fields "version" <> `Int 1 then failwith "Versione metadati non supportata";
  let jobs = List.map (fun json ->
    let f = as_object json in
    { id = as_string (field f "id");
      sources = string_list (field f "sources");
      dependencies = string_list (field f "dependencies");
      state = state_of_string (as_string (field f "state"));
      sizes = List.map as_int64 (as_list (field f "sizes"));
      last_error = (match field f "last_error" with
        | `Null -> None | x -> Some (as_string x)) }) (as_list (field fields "jobs")) in
  let rec validate previous running = function
    | [] -> ()
    | j :: rest ->
        if not (valid_id j.id) || List.mem j.id previous then failwith "ID metadati non valido";
        if List.exists (fun d -> not (List.mem d previous)) j.dependencies then
          failwith "Dipendenze metadati non valide";
        let count = List.length j.sizes and total = List.length j.sources in
        if total > 1_000_000 || count > total || List.exists (fun n -> n < 0L) j.sizes then
          failwith "Progresso metadati non valido";
        if List.exists Filename.is_relative j.sources then failwith "Sorgente relativa nei metadati";
        if j.state = Completed && count <> total then failwith "Lavoro completed incompleto";
        let running = running + (if j.state = Running then 1 else 0) in
        if running > 1 then failwith "Piu lavori running nei metadati";
        validate (j.id :: previous) running rest
  in
  validate [] 0 jobs;
  jobs
