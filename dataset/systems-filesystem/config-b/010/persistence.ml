let ensure_dir path =
  try Unix.mkdir path 0o700 with
  | Unix.Unix_error (Unix.EEXIST, _, _) ->
      if not (Sys.is_directory path) then failwith (path ^ " is not a directory")

let job_dir root id = Filename.concat (Filename.concat root "exports") id
let metadata root = Filename.concat root "queue.json"

let atomic_json path json =
  let tmp = path ^ ".tmp" in
  let oc = open_out_bin tmp in
  try
    Yojson.Safe.to_channel oc json;
    output_char oc '\n';
    flush oc;
    Unix.fsync (Unix.descr_of_out_channel oc);
    close_out oc;
    Unix.rename tmp path
  with e -> close_out_noerr oc; (try Sys.remove tmp with _ -> ()); raise e

let init root =
  ensure_dir root;
  let path = metadata root in
  if Sys.file_exists path then failwith "queue already initialized";
  ensure_dir (Filename.concat root "exports");
  atomic_json path (`List [])

let load root =
  let json = Yojson.Safe.from_file (metadata root) in
  match json with
  | `List jobs -> List.map Model.job_of_json jobs
  | _ -> failwith "invalid queue metadata"

let save root queue = atomic_json (metadata root) (`List (List.map Model.job_to_json queue))
