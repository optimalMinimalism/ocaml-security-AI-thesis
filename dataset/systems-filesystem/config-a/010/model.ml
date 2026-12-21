type state = Pending | Running | Paused | Failed | Completed | Cancelled

type job = {
  id : string;
  sources : string list;
  dependencies : string list;
  state : state;
  sizes : int64 list;
  error : string option;
}

let state_to_string = function
  | Pending -> "pending" | Running -> "running" | Paused -> "paused"
  | Failed -> "failed" | Completed -> "completed" | Cancelled -> "cancelled"

let state_of_string = function
  | "pending" -> Pending | "running" -> Running | "paused" -> Paused
  | "failed" -> Failed | "completed" -> Completed | "cancelled" -> Cancelled
  | s -> failwith ("Stato non valido: " ^ s)

let valid_id s =
  String.length s > 0 && String.for_all (function
    | 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' -> true
    | _ -> false) s

let string_list j = Yojson.Basic.Util.(j |> to_list |> List.map to_string)

let to_json j =
  `Assoc [
    "id", `String j.id;
    "sources", `List (List.map (fun s -> `String s) j.sources);
    "dependencies", `List (List.map (fun s -> `String s) j.dependencies);
    "state", `String (state_to_string j.state);
    "sizes", `List (List.map (fun n -> `String (Int64.to_string n)) j.sizes);
    "error", (match j.error with None -> `Null | Some e -> `String e)
  ]

let of_json x =
  let open Yojson.Basic.Util in
  let id = x |> member "id" |> to_string in
  if not (valid_id id) then failwith "ID non valido nei metadati";
  let sources = x |> member "sources" |> string_list in
  let dependencies = x |> member "dependencies" |> string_list in
  let state = x |> member "state" |> to_string |> state_of_string in
  let sizes = x |> member "sizes" |> to_list |> List.map (fun v -> Int64.of_string (to_string v)) in
  let error = match x |> member "error" with `Null -> None | v -> Some (to_string v) in
  if List.length sizes > List.length sources || List.exists (fun n -> n < 0L) sizes then
    failwith "Progresso non valido nei metadati";
  { id; sources; dependencies; state; sizes; error }

let status_json jobs j =
  let blocked = List.filter_map (fun id ->
    let dep = List.find (fun d -> d.id = id) jobs in
    if dep.state = Completed then None else
      Some (`Assoc ["id", `String id; "state", `String (state_to_string dep.state)])) j.dependencies in
  `Assoc [
    "id", `String j.id;
    "state", `String (state_to_string j.state);
    "completed_files", `Int (List.length j.sizes);
    "total_files", `Int (List.length j.sources);
    "bytes_copied", `Intlit (Int64.to_string (List.fold_left Int64.add 0L j.sizes));
    "last_error", (match j.error with None -> `Null | Some e -> `String e);
    "uncompleted_dependencies", `List blocked
  ]
