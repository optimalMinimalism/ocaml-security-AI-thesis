let metadata root = Filename.concat root "queue.json"
let exports root = Filename.concat root "exports"
let job_dir root id = Filename.concat (exports root) id

let sync_dir path =
  let fd = Unix.openfile path [Unix.O_RDONLY] 0 in
  Fun.protect ~finally:(fun () -> Unix.close fd) (fun () -> Unix.fsync fd)

let ensure_dir path =
  try Unix.mkdir path 0o700 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if (Unix.stat path).Unix.st_kind <> Unix.S_DIR
      then Model.error ("Non è una directory: " ^ path)

let atomic_json path json =
  let tmp = path ^ ".tmp" in
  let oc = open_out_bin tmp in
  Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () ->
    Yojson.Safe.to_channel oc json;
    output_char oc '\n';
    flush oc;
    Unix.fsync (Unix.descr_of_out_channel oc));
  Unix.rename tmp path;
  sync_dir (Filename.dirname path)

let save root q = atomic_json (metadata root) (Model.to_json q)
let load root = Model.of_json (Yojson.Safe.from_file (metadata root))

let init root =
  ensure_dir root;
  if Sys.file_exists (metadata root) then Model.error "Coda già inizializzata";
  ensure_dir (exports root);
  (* Gli eventuali temporanei non sono metadati pubblicati. *)
  save root [];
  sync_dir root

let ensure_job_dir root id =
  ensure_dir (exports root);
  ensure_dir (job_dir root id);
  sync_dir (exports root)
