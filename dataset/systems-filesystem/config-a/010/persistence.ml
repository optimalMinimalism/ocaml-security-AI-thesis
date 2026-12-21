let ensure_dir path =
  try Unix.mkdir path 0o700 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if (Unix.stat path).Unix.st_kind <> Unix.S_DIR then failwith (path ^ " non è una directory")

let atomic_json path json =
  let dir = Filename.dirname path in
  let tmp, oc = Filename.open_temp_file ~temp_dir:dir ".queue-" ".tmp" in
  try
    Yojson.Safe.to_channel oc json;
    output_char oc '\n';
    flush oc;
    Unix.fsync (Unix.descr_of_out_channel oc);
    close_out oc;
    Unix.rename tmp path
  with e -> close_out_noerr oc; (try Sys.remove tmp with _ -> ()); raise e

let metadata root = Filename.concat root "queue.json"

let save root jobs =
  let json = `Assoc ["version", `Int 1; "jobs", `List (List.map (fun j ->
    Yojson.Safe.from_string (Yojson.Basic.to_string (Model.to_json j))) jobs)] in
  atomic_json (metadata root) json

let init root =
  ensure_dir root;
  let file = metadata root in
  if Sys.file_exists file then failwith "La coda è già inizializzata";
  ensure_dir (Filename.concat root "exports");
  save root []

let load root =
  let open Yojson.Basic.Util in
  let j = Yojson.Basic.from_file (metadata root) in
  if j |> member "version" |> to_int <> 1 then failwith "Versione della coda non supportata";
  j |> member "jobs" |> to_list |> List.map Model.of_json
