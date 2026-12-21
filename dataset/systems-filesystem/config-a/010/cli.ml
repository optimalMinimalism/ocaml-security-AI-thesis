open Model

let safe j = Yojson.Safe.from_string (Yojson.Basic.to_string j)
let statuses jobs = `List (List.map (fun j -> safe (status_json jobs j)) jobs)
let response jobs = `Assoc ["ok", `Bool true; "jobs", statuses jobs]
let find jobs id = match List.find_opt (fun j -> j.id = id) jobs with
  | Some j -> j | None -> failwith ("Lavoro inesistente: " ^ id)

let add root jobs arg =
  let open Yojson.Basic.Util in
  let x = Yojson.Basic.from_string arg in
  let id = x |> member "id" |> to_string in
  let strings key = x |> member key |> to_list |> List.map to_string in
  let sources = strings "sources" and dependencies = strings "dependencies" in
  if not (valid_id id) then failwith "ID non valido";
  if List.exists (fun j -> j.id = id) jobs then failwith "ID già presente";
  List.iter (fun d -> ignore (find jobs d)) dependencies;
  List.iter (fun path ->
    if Filename.is_relative path then failwith ("Percorso non assoluto: " ^ path);
    if (Unix.stat path).Unix.st_kind <> Unix.S_REG then failwith ("Sorgente non regolare: " ^ path)) sources;
  if List.length sources > 1000000 then failwith "Troppe sorgenti per nomi a sei cifre";
  let j = { id; sources; dependencies; state = Pending; sizes = []; error = None } in
  let jobs = jobs @ [j] in Persistence.save root jobs; response jobs

let transition root jobs command id =
  let j = find jobs id in
  let next, error = match command, j.state with
    | "pause", (Pending | Running) -> Paused, j.error
    | "resume", Paused -> Pending, j.error
    | "retry", Failed -> Pending, None
    | "cancel", (Pending | Running | Paused | Failed) -> Cancelled, j.error
    | _ -> failwith ("Transizione non ammessa da " ^ state_to_string j.state)
  in
  let j = { j with state = next; error } in
  let jobs = List.map (fun old -> if old.id = id then j else old) jobs in
  Persistence.save root jobs; response jobs

let run argv =
  if Array.length argv < 3 then failwith "Uso: export_queue COMANDO RADICE [ARGOMENTO]";
  let command = argv.(1) and root = argv.(2) in
  let argc = Array.length argv in
  if command = "init" && argc = 3 then (Persistence.init root; response [])
  else begin
    let jobs = Persistence.load root in
    match command, argc with
    | "add", 4 -> add root jobs argv.(3)
    | ("pause" | "resume" | "retry" | "cancel"), 4 -> transition root jobs command argv.(3)
    | "status", 3 -> response jobs
    | "status", 4 -> let j = find jobs argv.(3) in
        `Assoc ["ok", `Bool true; "job", safe (status_json jobs j)]
    | "step", 3 ->
        let jobs, selected = Processor.step root jobs in
        `Assoc ["ok", `Bool true; "processed", (match selected with None -> `Null | Some j -> `String j.id);
                "jobs", statuses jobs]
    | _ -> failwith "Comando o numero di argomenti non valido"
  end
