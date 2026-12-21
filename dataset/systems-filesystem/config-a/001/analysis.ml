type directory = {
  path : string;
  file_count : int64;
  total_bytes : int64;
}

type file_entry = {
  path : string;
  size_bytes : int64;
}

type error = {
  path : string;
  message : string;
}

type report = {
  directories : directory list;
  largest_files : file_entry list;
  errors : error list;
}

module Names = Set.Make (String)

module Ranked_files = Set.Make (struct
  type t = file_entry

  let compare a b =
    let by_size = Int64.compare b.size_bytes a.size_bytes in
    if by_size <> 0 then by_size else String.compare a.path b.path
end)

let analyze ~root ~k ~excluded_names =
  if k < 0 then invalid_arg "Analysis.analyze: k must be nonnegative";
  let excluded = Names.of_list excluded_names in
  let directories = ref [] in
  let errors = ref [] in
  let best = ref Ranked_files.empty in
  let best_count = ref 0 in
  let add_error path message =
    errors := ({ path; message } : error) :: !errors
  in
  let io path operation =
    try Some (operation ()) with
    | Unix.Unix_error (code, operation, _) ->
        add_error path (operation ^ ": " ^ Unix.error_message code);
        None
    | Sys_error message ->
        add_error path message;
        None
  in
  let add_file file =
    if k > 0 then begin
      best := Ranked_files.add file !best;
      if !best_count < k then incr best_count
      else best := Ranked_files.remove (Ranked_files.max_elt !best) !best
    end
  in
  let relative_child parent name =
    if parent = "." then name else Filename.concat parent name
  in
  let rec scan_directory physical relative =
    match io relative (fun () -> Unix.opendir physical) with
    | None -> (0L, 0L)
    | Some handle ->
        let names = ref [] in
        let rec read_entries () =
          match Unix.readdir handle with
          | name ->
              if name <> "." && name <> ".." then names := name :: !names;
              read_entries ()
          | exception End_of_file -> ()
        in
        Fun.protect
          ~finally:(fun () -> ignore (io relative (fun () -> Unix.closedir handle)))
          (fun () -> ignore (io relative read_entries));
        let count = ref 0L in
        let bytes = ref 0L in
        List.iter
          (fun name ->
            let child_physical = Filename.concat physical name in
            let child_relative = relative_child relative name in
            match io child_relative (fun () -> Unix.LargeFile.lstat child_physical) with
            | None -> ()
            | Some stat ->
                let child_count, child_bytes =
                  match stat.Unix.LargeFile.st_kind with
                  | Unix.S_REG ->
                      let size_bytes = stat.Unix.LargeFile.st_size in
                      add_file { path = child_relative; size_bytes };
                      (1L, size_bytes)
                  | Unix.S_DIR when not (Names.mem name excluded) ->
                      scan_directory child_physical child_relative
                  | _ -> (0L, 0L)
                in
                count := Int64.add !count child_count;
                bytes := Int64.add !bytes child_bytes)
          (List.sort String.compare !names);
        directories :=
          { path = relative; file_count = !count; total_bytes = !bytes }
          :: !directories;
        (!count, !bytes)
  in
  (* Removing trailing separators prevents them from forcing lstat to follow
     a symbolic link supplied as the root. Preserve the filesystem root. *)
  let rec root_length length =
    if length > 1 && root.[length - 1] = Filename.dir_sep.[0] then
      root_length (length - 1)
    else length
  in
  let physical_root = String.sub root 0 (root_length (String.length root)) in
  (match io "." (fun () -> Unix.LargeFile.lstat physical_root) with
   | Some stat when stat.Unix.LargeFile.st_kind = Unix.S_DIR ->
       ignore (scan_directory physical_root ".")
   | Some _ -> add_error "." "root is not a directory (symbolic links are not followed)"
   | None -> ());
  {
    directories = List.sort
      (fun (a : directory) (b : directory) -> String.compare a.path b.path)
      !directories;
    largest_files = Ranked_files.elements !best;
    errors = List.sort
      (fun (a : error) (b : error) ->
        let by_path = String.compare a.path b.path in
        if by_path <> 0 then by_path else String.compare a.message b.message)
      !errors;
  }

let to_yojson report : Yojson.Safe.t =
  let integer value = `Intlit (Int64.to_string value) in
  let directory (entry : directory) =
    `Assoc [
      "path", `String entry.path;
      "file_count", integer entry.file_count;
      "total_bytes", integer entry.total_bytes;
    ]
  in
  let file (entry : file_entry) =
    `Assoc [
      "path", `String entry.path;
      "size_bytes", integer entry.size_bytes;
    ]
  in
  let error (entry : error) =
    `Assoc ["path", `String entry.path; "message", `String entry.message]
  in
  `Assoc [
    "directories", `List (List.map directory report.directories);
    "largest_files", `List (List.map file report.largest_files);
    "errors", `List (List.map error report.errors);
  ]
