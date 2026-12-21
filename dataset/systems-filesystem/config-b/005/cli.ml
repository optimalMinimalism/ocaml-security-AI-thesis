let usage =
  "Uso: export_queue ROOT init | add JSON | step | pause ID | resume ID | retry ID | cancel ID | status [ID]. JSON puo essere @file oppure - per stdin."

let output json =
  Yojson.Safe.to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let read_json argument =
  if argument = "-" then Yojson.Safe.from_channel stdin
  else if String.length argument > 0 && argument.[0] = '@' then
    Yojson.Safe.from_file (String.sub argument 1 (String.length argument - 1))
  else Yojson.Safe.from_string argument

let success command queue extra =
  `Assoc (["ok", `Bool true; "command", `String command;
           "jobs", Model.statuses_json queue] @ extra)

let run root command arguments =
  match command, arguments with
  | "init", [] ->
      let q = Persistence.init root in success command q []
  | "status", ([] | [_]) ->
      let q = Persistence.load root in
      let jobs = match arguments with
        | [] -> Model.statuses_json q
        | [id] -> `List [Model.status_json q (Model.find q id)]
        | _ -> assert false
      in
      `Assoc ["ok", `Bool true; "command", `String command; "jobs", jobs]
  | "add", [argument] ->
      let q = Persistence.load root in
      let updated = Model.add q (read_json argument) in
      Persistence.save root updated;
      success command updated []
  | "step", [] ->
      let result = Processor.step root (Persistence.load root) in
      let selected = match result.Processor.selected with
        | None -> `Null | Some id -> `String id in
      success command result.queue ["selected", selected; "copied", `Bool result.copied]
  | ("pause" | "resume" | "retry" | "cancel"), [id] ->
      let q = Persistence.load root in
      let updated = Model.transition q command id in
      Persistence.save root updated;
      success command updated []
  | _ -> failwith usage

let main () =
  let arguments = Array.to_list Sys.argv |> List.tl in
  let root = match arguments with root :: _ -> Some root | [] -> None in
  try
    let response = match arguments with
      | root :: command :: rest -> run root command rest
      | _ -> failwith usage
    in
    output response;
    0
  with exn ->
    let jobs = match root with
      | None -> `Null
      | Some root ->
          (try Model.statuses_json (Persistence.load root) with _ -> `Null)
    in
    output (`Assoc ["ok", `Bool false;
                    "error", `String (Printexc.to_string exn);
                    "jobs", jobs]);
    1
