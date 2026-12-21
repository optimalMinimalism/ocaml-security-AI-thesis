open Model

let replace jobs updated = List.map (fun j -> if j.id = updated.id then updated else j) jobs
let save_job root jobs j = let jobs = replace jobs j in Persistence.save root jobs; jobs
let copy_name i = Printf.sprintf "%06d" i

let copy_file src dir name =
  let tmp, oc = Filename.open_temp_file ~temp_dir:dir ".copy-" ".tmp" in
  try
    let ic = open_in_bin src in
    let count = ref 0L in
    (try
       let buf = Bytes.create 65536 in
       let rec loop () =
         let n = input ic buf 0 (Bytes.length buf) in
         if n <> 0 then begin
           output oc buf 0 n;
           count := Int64.add !count (Int64.of_int n);
           loop ()
         end
       in
       loop (); close_in ic
     with e -> close_in_noerr ic; raise e);
    flush oc;
    Unix.fsync (Unix.descr_of_out_channel oc);
    close_out oc;
    Unix.rename tmp (Filename.concat dir name);
    !count
  with e -> close_out_noerr oc; (try Sys.remove tmp with _ -> ()); raise e

let manifest j =
  let files = List.mapi (fun i (source, size) ->
    `Assoc ["source", `String source; "copy", `String (copy_name i);
            "size", `Intlit (Int64.to_string size)])
    (List.combine j.sources j.sizes) in
  `Assoc ["id", `String j.id;
          "dependencies", `List (List.map (fun s -> `String s) j.dependencies);
          "files", `List files]

let step root jobs =
  let eligible j = j.state = Pending && List.for_all (fun id ->
    (List.find (fun d -> d.id = id) jobs).state = Completed) j.dependencies in
  let selected = match List.find_opt (fun j -> j.state = Running) jobs with
    | Some j -> Some j | None -> List.find_opt eligible jobs in
  match selected with
  | None -> jobs, None
  | Some original ->
      let j = { original with state = Running } in
      let jobs = if original.state = Running then jobs else save_job root jobs j in
      let dir = Filename.concat (Filename.concat root "exports") j.id in
      let fail jobs j e =
        let failed = { j with state = Failed; error = Some (Printexc.to_string e) } in
        let jobs = save_job root jobs failed in jobs, Some failed
      in
      let finish jobs j =
        try
          Persistence.ensure_dir dir;
          Persistence.atomic_json (Filename.concat dir "manifest.json") (manifest j);
          let done_job = { j with state = Completed; error = None } in
          let jobs = save_job root jobs done_job in jobs, Some done_job
        with e -> fail jobs j e
      in
      if List.length j.sizes = List.length j.sources then finish jobs j
      else
        let copied = try
          Persistence.ensure_dir dir;
          let i = List.length j.sizes in
          let size = copy_file (List.nth j.sources i) dir (copy_name i) in
          Ok size
        with e -> Error e in
        match copied with
        | Error e -> fail jobs j e
        | Ok size ->
            let j = { j with sizes = j.sizes @ [size] } in
            let jobs = save_job root jobs j in
            if List.length j.sizes = List.length j.sources then finish jobs j
            else jobs, Some j
