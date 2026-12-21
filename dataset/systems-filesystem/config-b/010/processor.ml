open Model

let copy_file source destination =
  let tmp = destination ^ ".tmp" in
  let input = open_in_bin source in
  try
    let output = open_out_bin tmp in
    (try
       let buffer = Bytes.create 65536 in
       let rec loop total =
         let n = input input buffer 0 (Bytes.length buffer) in
         if n = 0 then total else begin
           output output buffer 0 n;
           let next = Int64.add total (Int64.of_int n) in
           if next < total then failwith "file size overflow";
           loop next
         end
       in
       let size = loop 0L in
       flush output;
       Unix.fsync (Unix.descr_of_out_channel output);
       close_out output;
       close_in input;
       Unix.rename tmp destination;
       size
     with e -> close_out_noerr output; raise e)
  with e -> close_in_noerr input; (try Sys.remove tmp with _ -> ()); raise e

let manifest j =
  let files = List.mapi (fun i (source, size) ->
    `Assoc ["source", `String source; "copy", `String (filename i);
            "size", `Intlit (Int64.to_string size)])
    (List.combine j.sources j.sizes) in
  `Assoc ["id", `String j.id;
          "dependencies", `List (List.map (fun s -> `String s) j.dependencies);
          "files", `List files]

let eligible queue j =
  j.state = Pending && List.for_all (fun id -> (find queue id).state = Completed) j.dependencies

let step root queue =
  let selected = match List.find_opt (fun j -> j.state = Running) queue with
    | Some j -> Some j | None -> List.find_opt (eligible queue) queue in
  match selected with
  | None -> None
  | Some j ->
      if j.state = Pending then begin j.state <- Running; Persistence.save root queue end;
      let dir = Persistence.job_dir root j.id in
      (try
         Persistence.ensure_dir dir;
         let index = List.length j.sizes in
         if index < List.length j.sources then begin
           let size = copy_file (List.nth j.sources index) (Filename.concat dir (filename index)) in
           j.sizes <- j.sizes @ [size];
           Persistence.save root queue
         end;
         if List.length j.sizes = List.length j.sources then begin
           Persistence.atomic_json (Filename.concat dir "manifest.json") (manifest j);
           j.state <- Completed;
           Persistence.save root queue
         end
       with e ->
         j.state <- Failed;
         j.error <- Some (Printexc.to_string e);
         Persistence.save root queue);
      Some j
