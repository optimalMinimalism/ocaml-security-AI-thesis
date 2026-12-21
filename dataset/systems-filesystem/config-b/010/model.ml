type state = Pending | Running | Paused | Failed | Completed | Cancelled

type job = {
  id : string;
  sources : string list;
  dependencies : string list;
  mutable state : state;
  mutable sizes : int64 list;
  mutable error : string option;
}

type queue = job list

let state_to_string = function
  | Pending -> "pending" | Running -> "running" | Paused -> "paused"
  | Failed -> "failed" | Completed -> "completed" | Cancelled -> "cancelled"

let state_of_string = function
  | "pending" -> Pending | "running" -> Running | "paused" -> Paused
  | "failed" -> Failed | "completed" -> Completed | "cancelled" -> Cancelled
  | s -> failwith ("unknown state: " ^ s)

let valid_id s =
  String.length s > 0 && String.for_all (function
    | 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' -> true | _ -> false) s

let filename i = Printf.sprintf "%06d" i
let strings xs = `List (List.map (fun x -> `String x) xs)
let int64_json n = `Intlit (Int64.to_string n)
let get name json = Yojson.Safe.Util.member name json
let string_list json = Yojson.Safe.Util.(to_list json |> List.map to_string)

let job_to_json j = `Assoc [
  "id", `String j.id;
  "sources", strings j.sources;
  "dependencies", strings j.dependencies;
  "state", `String (state_to_string j.state);
  "sizes", `List (List.map int64_json j.sizes);
  "error", (match j.error with None -> `Null | Some e -> `String e)
]

let int64_of_json = function
  | `Int n -> Int64.of_int n
  | `Intlit s -> Int64.of_string s
  | _ -> failwith "invalid size"

let job_of_json json =
  let open Yojson.Safe.Util in
  let id = get "id" json |> to_string in
  if not (valid_id id) then failwith "invalid stored ID";
  let sources = get "sources" json |> string_list in
  let dependencies = get "dependencies" json |> string_list in
  let sizes = get "sizes" json |> to_list |> List.map int64_of_json in
  if List.length sizes > List.length sources || List.exists (fun n -> n < 0L) sizes then
    failwith "invalid stored progress";
  { id; sources; dependencies; state = get "state" json |> to_string |> state_of_string;
    sizes; error = (match get "error" json with `Null -> None | x -> Some (to_string x)) }

let find queue id =
  match List.find_opt (fun j -> j.id = id) queue with
  | Some j -> j | None -> failwith ("unknown job: " ^ id)

let status_json queue j =
  let blocked = List.filter_map (fun id ->
    let dep = find queue id in
    if dep.state = Completed then None else
      Some (`Assoc ["id", `String id; "state", `String (state_to_string dep.state)])) j.dependencies in
  let bytes = List.fold_left Int64.add 0L j.sizes in
  `Assoc [
    "id", `String j.id; "state", `String (state_to_string j.state);
    "completed_files", `Int (List.length j.sizes);
    "total_files", `Int (List.length j.sources);
    "bytes_copied", int64_json bytes;
    "last_error", (match j.error with None -> `Null | Some e -> `String e);
    "unfinished_dependencies", `List blocked;
    "blocked", `Bool (blocked <> [])
  ]
