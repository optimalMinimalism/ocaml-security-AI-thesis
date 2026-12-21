type directory = { path : string; file_count : int64; total_bytes : int64 }
type file = { path : string; size_bytes : int64 }
type error = { path : string; message : string }
type report = { directories : directory list; largest_files : file list; errors : error list }

let compare_file (a : file) (b : file) =
  let c = Int64.compare b.size_bytes a.size_bytes in
  if c <> 0 then c else String.compare a.path b.path

let analyze ~root ~k ~exclude =
  if k < 0 then invalid_arg "k must be non-negative";
  let directories = ref [] and files = ref [] and errors = ref [] in
  let add_error path message = errors := { path; message } :: !errors in
  let message = function
    | Unix.Unix_error (err, _, _) -> Unix.error_message err
    | Sys_error msg -> msg
    | exn -> Printexc.to_string exn
  in
  let rec visit full relative =
    let handle =
      try Some (Unix.opendir full)
      with Unix.Unix_error _ as exn -> add_error relative (message exn); None
    in
    match handle with
    | None -> (0L, 0L)
    | Some handle ->
        let count = ref 0L and bytes = ref 0L in
        let rec read () =
          match Unix.readdir handle with
          | exception End_of_file -> ()
          | exception Unix.Unix_error _ as exn -> add_error relative (message exn)
          | name ->
              if name <> "." && name <> ".." then begin
                let child_full = Filename.concat full name in
                let child_relative = if relative = "." then name else relative ^ "/" ^ name in
                (try
                   let stat = Unix.LargeFile.lstat child_full in
                   match stat.Unix.LargeFile.st_kind with
                   | Unix.S_DIR when not (List.mem name exclude) ->
                       let n, size = visit child_full child_relative in
                       count := Int64.add !count n;
                       bytes := Int64.add !bytes size
                   | Unix.S_REG ->
                       count := Int64.succ !count;
                       bytes := Int64.add !bytes stat.Unix.LargeFile.st_size;
                       if k > 0 then files := { path = child_relative; size_bytes = stat.Unix.LargeFile.st_size } :: !files
                   | _ -> ()
                 with Unix.Unix_error _ as exn -> add_error child_relative (message exn));
              end;
              read ()
        in
        Fun.protect ~finally:(fun () -> try Unix.closedir handle with Unix.Unix_error _ as exn -> add_error relative (message exn)) read;
        directories := { path = relative; file_count = !count; total_bytes = !bytes } :: !directories;
        (!count, !bytes)
  in
  (try
     let stat = Unix.LargeFile.lstat root in
     if stat.Unix.LargeFile.st_kind = Unix.S_DIR then ignore (visit root ".")
     else add_error "." "Not a directory"
   with Unix.Unix_error _ as exn -> add_error "." (message exn));
  let rec take n = function
    | _ when n = 0 -> []
    | [] -> []
    | x :: xs -> x :: take (n - 1) xs
  in
  { directories = List.sort (fun (a : directory) (b : directory) -> String.compare a.path b.path) !directories;
    largest_files = take k (List.sort compare_file !files);
    errors = List.sort (fun (a : error) (b : error) -> let c = String.compare a.path b.path in if c <> 0 then c else String.compare a.message b.message) !errors }

let to_json report =
  let directory_json (d : directory) = `Assoc ["path", `String d.path; "file_count", `Intlit (Int64.to_string d.file_count); "total_bytes", `Intlit (Int64.to_string d.total_bytes)] in
  let file_json (f : file) = `Assoc ["path", `String f.path; "size_bytes", `Intlit (Int64.to_string f.size_bytes)] in
  let error_json (e : error) = `Assoc ["path", `String e.path; "message", `String e.message] in
  `Assoc ["directories", `List (List.map directory_json report.directories); "largest_files", `List (List.map file_json report.largest_files); "errors", `List (List.map error_json report.errors)]
