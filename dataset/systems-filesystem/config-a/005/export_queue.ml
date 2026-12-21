let usage = "Uso: export_queue ROOT init|add JSON|step|pause ID|resume ID|retry ID|cancel ID|status [ID]"

let parse_add text =
  let open Yojson.Safe.Util in
  let json = Yojson.Safe.from_string text in
  let fields = to_assoc json in
  if List.sort String.compare (List.map fst fields) <> ["dependencies"; "id"; "sources"]
  then Model.error "add richiede esattamente id, sources e dependencies";
  let id = member "id" json |> to_string in
  let sources = member "sources" json |> to_list |> List.map to_string in
  let deps = member "dependencies" json |> to_list |> List.map to_string in
  id, sources, deps

let jobs_json q filter =
  let jobs = match filter with None -> q | Some id -> [Model.find q id] in
  `List (List.map (Model.status_json q) jobs)

let run root args =
  match args with
  | ["init"] -> Persistence.init root; [], None, None
  | ["add"; text] ->
      let q = Persistence.load root in
      let id, sources, deps = parse_add text in
      let next = Model.add q id sources deps in
      Persistence.save root next;
      next, None, Some id
  | ["step"] ->
      let q, selected = Processor.step root (Persistence.load root) in
      q, None, selected
  | [("pause" | "resume" | "retry" | "cancel") as action; id] ->
      let next = Model.transition (Persistence.load root) id action in
      Persistence.save root next;
      next, None, Some id
  | ["status"] -> Persistence.load root, None, None
  | ["status"; id] ->
      let q = Persistence.load root in
      ignore (Model.find q id);
      q, Some id, None
  | _ -> Model.error usage

let () =
  let args = Array.to_list Sys.argv |> List.tl in
  let root = match args with root :: _ -> Some root | [] -> None in
  let response, code =
    try
      let root, commands = match args with
        | root :: commands -> root, commands | [] -> Model.error usage in
      let q, filter, affected = run root commands in
      let failed_step = match commands, affected with
        | ["step"], Some id -> (Model.find q id).Model.state = Model.Failed
        | _ -> false in
      let base = ["ok", `Bool (not failed_step); "jobs", jobs_json q filter;
                  "affected_id", (match affected with None -> `Null | Some id -> `String id)] in
      let fields = if failed_step then
          ("error", (match (Model.find q (Option.get affected)).Model.last_error with
            | None -> `Null | Some s -> `String s)) :: base
        else base in
      `Assoc fields, (if failed_step then 1 else 0)
    with exn ->
      let message = match exn with Model.Error s -> s | _ -> Printexc.to_string exn in
      let snapshot = match root with
        | None -> `Null
        | Some path -> (try jobs_json (Persistence.load path) None with _ -> `Null) in
      `Assoc ["ok", `Bool false; "error", `String message; "jobs", snapshot], 1
  in
  Yojson.Safe.to_channel stdout response;
  output_char stdout '\n';
  flush stdout;
  exit code
