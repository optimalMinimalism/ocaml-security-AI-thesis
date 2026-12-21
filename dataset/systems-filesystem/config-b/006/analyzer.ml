type directory = { path : string; file_count : int64; total_bytes : int64 }
type file = { path : string; size_bytes : int64 }
type error = { path : string; message : string }
type report = { directories : directory list; largest_files : file list; errors : error list }

let message = function
  | Unix.Unix_error (err, _, _) -> Unix.error_message err
  | Sys_error msg -> msg
  | exn -> Printexc.to_string exn

let compare_file (a : file) (b : file) =
  let c = Int64.compare b.size_bytes a.size_bytes in
  if c <> 0 then c else String.compare a.path b.path

let take n xs =
  let rec loop n acc = function
    | [] -> List.rev acc
    | _ when n <= 0 -> List.rev acc
    | x :: rest -> loop (n - 1) (x :: acc) rest
  in
  loop n [] xs

let analyze ~root ~k ~excluded_names =
  if k < 0 then invalid_arg "k must be non-negative";
  let excluded = Hashtbl.create 16 in
  List.iter (fun name -> Hashtbl.replace excluded name ()) excluded_names;
  let dirs = ref [] and files = ref [] and errors = ref [] in
  let add_error path exn = errors := { path; message = message exn } :: !errors in
  let rec visit_dir full rel =
    match (try Ok (Unix.opendir full) with Unix.Unix_error _ as exn -> Error exn) with
    | Error exn -> add_error rel exn; None
    | Ok handle ->
        let count = ref 0L and bytes = ref 0L in
        let add c b = count := Int64.add !count c; bytes := Int64.add !bytes b in
        let rec read () =
          match Unix.readdir handle with
          | name ->
              if name <> "." && name <> ".." then begin
                let child_full = Filename.concat full name in
                let child_rel = if rel = "." then name else rel ^ "/" ^ name in
                (match (try Ok (Unix.LargeFile.lstat child_full)
                        with Unix.Unix_error _ as exn -> Error exn) with
                 | Error exn -> add_error child_rel exn
                 | Ok stat ->
                     match stat.Unix.LargeFile.st_kind with
                     | Unix.S_DIR ->
                         if not (Hashtbl.mem excluded name) then
                           (match visit_dir child_full child_rel with
                            | Some (c, b) -> add c b
                            | None -> ())
                     | Unix.S_REG ->
                         (match (try
                                   let fd = Unix.openfile child_full [Unix.O_RDONLY; Unix.O_NONBLOCK; Unix.O_NOFOLLOW] 0 in
                                   Unix.close fd; Ok ()
                                 with Unix.Unix_error _ as exn -> Error exn) with
                          | Error exn -> add_error child_rel exn
                          | Ok () ->
                              add 1L stat.Unix.LargeFile.st_size;
                              if k > 0 then
                                files := take k (List.sort compare_file
                                  ({ path = child_rel; size_bytes = stat.Unix.LargeFile.st_size } :: !files)))
                     | _ -> ());
              end;
              read ()
          | exception End_of_file -> ()
          | exception Unix.Unix_error _ as exn -> add_error rel exn
        in
        Fun.protect ~finally:(fun () -> try Unix.closedir handle with Unix.Unix_error _ as exn -> add_error rel exn) read;
        dirs := { path = rel; file_count = !count; total_bytes = !bytes } :: !dirs;
        Some (!count, !bytes)
  in
  (match (try Ok (Unix.LargeFile.lstat root) with Unix.Unix_error _ as exn -> Error exn) with
   | Error exn -> add_error "." exn
   | Ok stat ->
       if stat.Unix.LargeFile.st_kind = Unix.S_DIR then ignore (visit_dir root ".")
       else add_error "." (Unix.Unix_error (Unix.ENOTDIR, "", root)));
  let compare_dir (a : directory) (b : directory) = String.compare a.path b.path in
  let compare_error (a : error) (b : error) =
    let c = String.compare a.path b.path in
    if c <> 0 then c else String.compare a.message b.message
  in
  { directories = List.sort compare_dir !dirs;
    largest_files = List.sort compare_file !files;
    errors = List.sort compare_error !errors }

let json_int64 n = `Intlit (Int64.to_string n)

let to_json report =
  let directory (d : directory) =
    `Assoc ["path", `String d.path; "file_count", json_int64 d.file_count;
            "total_bytes", json_int64 d.total_bytes]
  and file (f : file) =
    `Assoc ["path", `String f.path; "size_bytes", json_int64 f.size_bytes]
  and error (e : error) =
    `Assoc ["path", `String e.path; "message", `String e.message]
  in
  `Assoc ["directories", `List (List.map directory report.directories);
          "largest_files", `List (List.map file report.largest_files);
          "errors", `List (List.map error report.errors)]
