type policy = Skip | Overwrite

type summary = {
  mutable created : string list;
  mutable overwritten : string list;
  mutable skipped : string list;
  mutable directories_created : string list;
}

let empty_summary () =
  { created = []; overwritten = []; skipped = []; directories_created = [] }

let strings values = `List (List.map (fun value -> `String value) (List.rev values))

let summary_json summary =
  `Assoc [
    "created", strings summary.created;
    "overwritten", strings summary.overwritten;
    "skipped", strings summary.skipped;
    "directories_created", strings summary.directories_created
  ]

let status path =
  try Some (Unix.lstat path) with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> None
  | Unix.Unix_error (code, call, _) ->
      Common.fail ~path "lstat" (call ^ ": " ^ Unix.error_message code)

let require_directory path stat =
  if stat.Unix.st_kind <> Unix.S_DIR then
    Common.fail ~path "ensure_directory" "Il percorso esiste ma non è una directory reale"

(* Crea anche i genitori esterni della radice, senza includerli nel report. *)
let rec ensure_root path =
  match status path with
  | Some stat -> require_directory path stat
  | None ->
      let parent = Filename.dirname path in
      if parent <> path then ensure_root parent;
      Common.protect "mkdir" path (fun () -> Unix.mkdir path 0o755)

let write ~destination ~policy ~summary (plan : Expansion.t) =
  if destination = "" || String.contains destination '\000' then
    Common.fail ~path:destination "validate_destination" "Destinazione non valida";
  ensure_root destination;
  let full relative = Filename.concat destination relative in
  let rec ensure_directory relative =
    if relative <> "." then (
      let parent = Filename.dirname relative in
      ensure_directory parent;
      let path = full relative in
      match status path with
      | Some stat -> require_directory path stat
      | None ->
          Common.protect "mkdir" path (fun () -> Unix.mkdir path 0o755);
          summary.directories_created <- relative :: summary.directories_created)
  in
  List.iter ensure_directory plan.directories;
  List.iter (fun (file : Expansion.file) ->
    ensure_directory (Filename.dirname file.target);
    let path = full file.target in
    let exists = match status path with
      | None -> false
      | Some stat when stat.Unix.st_kind = Unix.S_REG -> true
      | Some _ ->
          Common.fail ~path "inspect_target" "Il target esiste ma non è un file regolare"
    in
    if exists && policy = Skip then
      summary.skipped <- file.target :: summary.skipped
    else (
      (* Legge il binario prima di aprire il target, anche se source e target coincidono. *)
      let contents = match file.content with
        | Expansion.Text text -> text
        | Expansion.Binary source -> Common.read_file source
      in
      Common.protect "write_file" path (fun () ->
        let channel = open_out_bin path in
        Fun.protect ~finally:(fun () -> close_out_noerr channel) (fun () ->
          output_string channel contents;
          close_out channel));
      if exists then summary.overwritten <- file.target :: summary.overwritten
      else summary.created <- file.target :: summary.created)) plan.files
