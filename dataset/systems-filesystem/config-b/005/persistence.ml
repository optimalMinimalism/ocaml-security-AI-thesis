let rec ensure_dir path =
  if Sys.file_exists path then begin
    if not (Sys.is_directory path) then failwith ("Non e una directory: " ^ path)
  end else begin
    let parent = Filename.dirname path in
    if parent <> path then ensure_dir parent;
    Unix.mkdir path 0o700
  end

let sync_dir path =
  let fd = Unix.openfile path [Unix.O_RDONLY] 0 in
  Fun.protect ~finally:(fun () -> Unix.close fd) (fun () -> Unix.fsync fd)

let write_all fd buffer length =
  let rec loop offset =
    if offset < length then begin
      let n = Unix.write fd buffer offset (length - offset) in
      if n = 0 then failwith "Scrittura senza progresso";
      loop (offset + n)
    end
  in loop 0

let atomic_json path json =
  let temporary = path ^ ".tmp" in
  let data = Bytes.of_string (Yojson.Safe.to_string json ^ "\n") in
  let fd = Unix.openfile temporary [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o600 in
  Fun.protect ~finally:(fun () -> Unix.close fd) (fun () ->
    write_all fd data (Bytes.length data);
    Unix.fsync fd);
  Unix.rename temporary path;
  sync_dir (Filename.dirname path)

let metadata root = Filename.concat root "queue.json"
let job_dir root id = Filename.concat (Filename.concat root "exports") id
let save root q = atomic_json (metadata root) (Model.to_json q)
let load root = Model.of_json (Yojson.Safe.from_file (metadata root))

let init root =
  ensure_dir root;
  if Sys.file_exists (metadata root) then failwith "Coda gia inizializzata";
  let exports = Filename.concat root "exports" in
  (* Non riutilizzare esportazioni appartenenti a una coda perduta. *)
  if Sys.file_exists exports && Array.length (Sys.readdir exports) <> 0 then
    failwith "Directory exports non vuota";
  ensure_dir exports;
  sync_dir root;
  save root [];
  []
