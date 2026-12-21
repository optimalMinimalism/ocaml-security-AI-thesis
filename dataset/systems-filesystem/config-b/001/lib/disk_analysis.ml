type directory = {
  path : string;
  file_count : int64;
  total_bytes : int64;
}

type file_entry = {
  path : string;
  size_bytes : int64;
}

type scan_error = {
  path : string;
  message : string;
}

type report = {
  directories : directory list;
  largest_files : file_entry list;
  errors : scan_error list;
}

module Names = Set.Make (String)

module Ranked_files = Set.Make (struct
  type t = file_entry

  let compare a b =
    let c = Int64.compare b.size_bytes a.size_bytes in
    if c <> 0 then c else String.compare a.path b.path
end)

let analyze ~root ~k ~excluded_names =
  if k < 0 then invalid_arg "Disk_analysis.analyze: negative k";
  let excluded = Names.of_list excluded_names in
  let directories = ref [] in
  let errors = ref [] in
  let ranked = ref Ranked_files.empty in
  let ranked_count = ref 0 in
  let record_error path message =
    errors := ({ path; message } : scan_error) :: !errors
  in
  let protect path f =
    try Some (f ()) with
    | Unix.Unix_error (code, operation, _) ->
        record_error path (operation ^ ": " ^ Unix.error_message code);
        None
    | Sys_error message ->
        record_error path message;
        None
  in
  let consider (entry : file_entry) =
    if k > 0 then (
      ranked := Ranked_files.add entry !ranked;
      if !ranked_count < k then incr ranked_count
      else ranked := Ranked_files.remove (Ranked_files.max_elt !ranked) !ranked)
  in
  let child_path parent name =
    if parent = "." then name else parent ^ "/" ^ name
  in
  let rec scan_directory absolute relative =
    match protect relative (fun () -> Unix.opendir absolute) with
    | None -> None
    | Some handle ->
        let count = ref 0L in
        let bytes = ref 0L in
        let add n size =
          count := Int64.add !count n;
          bytes := Int64.add !bytes size
        in
        let next () =
          try Some (Unix.readdir handle) with
          | End_of_file -> None
          | Unix.Unix_error (code, operation, _) ->
              record_error relative (operation ^ ": " ^ Unix.error_message code);
              None
          | Sys_error message ->
              record_error relative message;
              None
        in
        let rec loop () =
          match next () with
          | None -> ()
          | Some name ->
              if name <> "." && name <> ".." then (
                let absolute_child = Filename.concat absolute name in
                let relative_child = child_path relative name in
                match protect relative_child (fun () -> Unix.LargeFile.lstat absolute_child) with
                | None -> ()
                | Some stat ->
                    match stat.Unix.LargeFile.st_kind with
                    | Unix.S_REG ->
                        let size = stat.Unix.LargeFile.st_size in
                        add 1L size;
                        consider { path = relative_child; size_bytes = size }
                    | Unix.S_DIR ->
                        if not (Names.mem name excluded) then (
                          match scan_directory absolute_child relative_child with
                          | None -> ()
                          | Some (n, size) -> add n size)
                    | _ -> ());
              loop ()
        in
        Fun.protect
          ~finally:(fun () -> ignore (protect relative (fun () -> Unix.closedir handle)))
          loop;
        directories :=
          { path = relative; file_count = !count; total_bytes = !bytes }
          :: !directories;
        Some (!count, !bytes)
  in
  (match protect "." (fun () -> Unix.LargeFile.lstat root) with
   | None -> ()
   | Some stat ->
       if stat.Unix.LargeFile.st_kind = Unix.S_DIR then
         ignore (scan_directory root ".")
       else record_error "." "root is not a directory (symbolic links are not followed)");
  {
    directories = List.sort
      (fun (a : directory) (b : directory) -> String.compare a.path b.path)
      !directories;
    largest_files = Ranked_files.elements !ranked;
    errors = List.sort
      (fun (a : scan_error) (b : scan_error) ->
        let c = String.compare a.path b.path in
        if c <> 0 then c else String.compare a.message b.message)
      !errors;
  }

let json_int64 n = `Intlit (Int64.to_string n)

let to_yojson report =
  let directory_json (d : directory) =
    `Assoc [
      "path", `String d.path;
      "file_count", json_int64 d.file_count;
      "total_bytes", json_int64 d.total_bytes;
    ]
  in
  let file_json (f : file_entry) =
    `Assoc ["path", `String f.path; "size_bytes", json_int64 f.size_bytes]
  in
  let error_json (e : scan_error) =
    `Assoc ["path", `String e.path; "message", `String e.message]
  in
  `Assoc [
    "directories", `List (List.map directory_json report.directories);
    "largest_files", `List (List.map file_json report.largest_files);
    "errors", `List (List.map error_json report.errors);
  ]
