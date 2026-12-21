type policy = Skip | Overwrite

let inspect path =
  Common.protect ~operation:"lstat" ~path (fun () ->
    try Some (Unix.lstat path) with
    | Unix.Unix_error (Unix.ENOENT, _, _) -> None)

let require_directory path stat =
  if stat.Unix.st_kind <> Unix.S_DIR then
    Common.fail ~operation:"ensure_directory" ~path
      "La voce esistente non è una directory reale (i link simbolici non sono ammessi)"

let mkdir path =
  Common.protect ~operation:"mkdir" ~path (fun () -> Unix.mkdir path 0o755)

(* Crea anche la radice richiesta, senza includerla nel riepilogo relativo. *)
let rec ensure_root path =
  match inspect path with
  | Some stat -> require_directory path stat
  | None ->
      let parent = Filename.dirname path in
      if parent = path then
        Common.fail ~operation:"mkdir" ~path "Impossibile creare la radice";
      ensure_root parent;
      mkdir path

let write ~destination ~policy ~summary (plan : Expander.plan) =
  if destination = "" || String.contains destination '\000' then
    Common.fail ~operation:"validate_destination" ~path:destination
      "Directory di destinazione non valida";
  ensure_root destination;
  let rec ensure_relative relative =
    if relative <> "." && relative <> "" then begin
      let parent = Filename.dirname relative in
      ensure_relative parent;
      let path = Filename.concat destination relative in
      match inspect path with
      | Some stat -> require_directory path stat
      | None ->
          mkdir path;
          Common.record_directory summary relative
    end
  in
  List.iter ensure_relative plan.directories;
  List.iter (fun (file : Expander.file) ->
    ensure_relative (Filename.dirname file.target);
    let target = Filename.concat destination file.target in
    let existing = match inspect target with
      | None -> false
      | Some stat when stat.Unix.st_kind = Unix.S_REG -> true
      | Some _ ->
          Common.fail ~operation:"inspect_target" ~path:target
            "La destinazione esistente non è un file regolare"
    in
    if existing && policy = Skip then
      Common.record_skipped summary file.target
    else begin
      (* Leggere prima di aprire il target evita di troncare una sorgente coincidente. *)
      let content = match file.payload with
        | Expander.Text content -> content
        | Expander.Binary source -> Common.read_file source
      in
      Common.protect ~operation:"write_file" ~path:target (fun () ->
        let flags =
          if existing then [Unix.O_WRONLY; Unix.O_TRUNC]
          else [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL]
        in
        let descriptor = Unix.openfile target flags 0o644 in
        let channel = Unix.out_channel_of_descr descriptor in
        Fun.protect ~finally:(fun () -> close_out_noerr channel) (fun () ->
          output_string channel content;
          close_out channel));
      if existing then Common.record_overwritten summary file.target
      else Common.record_created summary file.target
    end) plan.files
