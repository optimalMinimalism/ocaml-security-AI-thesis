open Model

let success fields = `Assoc (("ok", `Bool true) :: fields)
let error message = `Assoc ["ok", `Bool false; "error", `String message]
let print json = print_endline (Yojson.Safe.to_string json)

let read_add path =
  let json = Yojson.Safe.from_file path in
  let open Yojson.Safe.Util in
  let id = member "id" json |> to_string in
  let sources = member "sources" json |> to_list |> List.map to_string in
  let dependencies = member "dependencies" json |> to_list |> List.map to_string in
  if not (valid_id id) then failwith "ID must contain only ASCII letters, digits and underscore";
  if List.length sources > 1000000 then failwith "too many sources";
  List.iter (fun path ->
    if Filename.is_relative path then failwith ("source is not absolute: " ^ path);
    if (Unix.stat path).Unix.st_kind <> Unix.S_REG then failwith ("source is not a regular file: " ^ path)) sources;
  { id; sources; dependencies; state = Pending; sizes = []; error = None }

let transition command j =
  match command, j.state with
  | "pause", (Pending | Running) -> j.state <- Paused
  | "resume", Paused -> j.state <- Pending
  | "retry", Failed -> j.state <- Pending; j.error <- None
  | "cancel", (Pending | Running | Paused | Failed) -> j.state <- Cancelled
  | _ -> failwith ("invalid transition: " ^ command ^ " from " ^ state_to_string j.state)

let run args =
  match args with
  | ["init"; root] -> Persistence.init root; success ["jobs", `List []]
  | ["add"; root; path] ->
      let queue = Persistence.load root in
      let j = read_add path in
      if List.exists (fun x -> x.id = j.id) queue then failwith "duplicate ID";
      List.iter (fun id -> ignore (find queue id)) j.dependencies;
      let queue = queue @ [j] in
      Persistence.save root queue;
      success ["job", status_json queue j]
  | ["step"; root] ->
      let queue = Persistence.load root in
      let job = Processor.step root queue in
      success ["job", (match job with None -> `Null | Some j -> status_json queue j)]
  | ["status"; root] ->
      let queue = Persistence.load root in
      success ["jobs", `List (List.map (status_json queue) queue)]
  | ["status"; root; id] ->
      let queue = Persistence.load root in
      success ["job", status_json queue (find queue id)]
  | [(("pause" | "resume" | "retry" | "cancel") as command); root; id] ->
      let queue = Persistence.load root in
      let j = find queue id in
      transition command j;
      Persistence.save root queue;
      success ["job", status_json queue j]
  | _ -> failwith "usage: export_queue init ROOT | add ROOT JSON_FILE | step ROOT | status ROOT [ID] | pause|resume|retry|cancel ROOT ID"

let () =
  try print (run (List.tl (Array.to_list Sys.argv)))
  with e -> print (error (Printexc.to_string e)); exit 1
