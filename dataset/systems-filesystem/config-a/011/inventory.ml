type entry = {
  path : string;
  size : int64;
  mtime : float;
}

type snapshot = entry list

type comparison = {
  added : string list;
  removed : string list;
  modified : string list;
  unchanged : string list;
  added_count : int;
  removed_count : int;
  modified_count : int;
  unchanged_count : int;
  size_delta : int64;
}

let normalize entries =
  let sorted = List.sort (fun a b -> String.compare a.path b.path) entries in
  let rec check = function
    | a :: (b :: _ as rest) ->
        if a.path = b.path then invalid_arg ("duplicate path: " ^ a.path);
        check rest
    | _ -> ()
  in
  check sorted;
  sorted

let scan root =
  let root_stat = Unix.LargeFile.lstat root in
  if root_stat.Unix.LargeFile.st_kind <> Unix.S_DIR then
    invalid_arg "scan: root must be a directory and not a symbolic link";
  let rec walk relative acc =
    let directory = if relative = "" then root else Filename.concat root relative in
    let handle = Unix.opendir directory in
    Fun.protect ~finally:(fun () -> Unix.closedir handle) (fun () ->
      let rec loop acc =
        match Unix.readdir handle with
        | name ->
            if name = "." || name = ".." then loop acc
            else
              let path = if relative = "" then name else Filename.concat relative name in
              let full = Filename.concat root path in
              let stat = Unix.LargeFile.lstat full in
              let acc =
                match stat.Unix.LargeFile.st_kind with
                | Unix.S_DIR -> walk path acc
                | Unix.S_REG ->
                    { path; size = stat.Unix.LargeFile.st_size;
                      mtime = stat.Unix.LargeFile.st_mtime } :: acc
                | _ -> acc
              in
              loop acc
        | exception End_of_file -> acc
      in
      loop acc)
  in
  normalize (walk "" [])

let json_of_entry e =
  `Assoc [ ("path", `String e.path);
           ("size", `String (Int64.to_string e.size));
           ("mtime", `Float e.mtime) ]

let save filename snapshot =
  let json = `List (List.map json_of_entry (normalize snapshot)) in
  let channel = open_out filename in
  Fun.protect ~finally:(fun () -> close_out_noerr channel) (fun () ->
    Yojson.Basic.pretty_to_channel channel json;
    output_char channel '\n';
    flush channel)

let entry_of_json = function
  | `Assoc fields ->
      let field name =
        match List.assoc_opt name fields with
        | Some value -> value
        | None -> invalid_arg ("missing field: " ^ name)
      in
      let path = match field "path" with
        | `String value -> value
        | _ -> invalid_arg "invalid path"
      in
      let size = match field "size" with
        | `String value -> Int64.of_string value
        | _ -> invalid_arg "invalid size"
      in
      let mtime = match field "mtime" with
        | `Float value -> value
        | `Int value -> float_of_int value
        | _ -> invalid_arg "invalid mtime"
      in
      if Int64.compare size 0L < 0 || not (Float.is_finite mtime) then
        invalid_arg "invalid entry metadata";
      { path; size; mtime }
  | _ -> invalid_arg "invalid inventory entry"

let load filename =
  match Yojson.Basic.from_file filename with
  | `List entries -> normalize (List.map entry_of_json entries)
  | _ -> invalid_arg "invalid inventory: expected an array"

let compare before after =
  let before = normalize before and after = normalize after in
  let total entries =
    List.fold_left (fun sum e -> Int64.add sum e.size) 0L entries
  in
  let size_delta = Int64.sub (total after) (total before) in
  let rec merge a b added removed modified unchanged =
    match a, b with
    | [], [] -> (List.rev added, List.rev removed, List.rev modified, List.rev unchanged)
    | [], y :: ys -> merge [] ys (y.path :: added) removed modified unchanged
    | x :: xs, [] -> merge xs [] added (x.path :: removed) modified unchanged
    | x :: xs, y :: ys ->
        let c = String.compare x.path y.path in
        if c < 0 then merge xs b added (x.path :: removed) modified unchanged
        else if c > 0 then merge a ys (y.path :: added) removed modified unchanged
        else if x.size <> y.size || x.mtime <> y.mtime then
          merge xs ys added removed (x.path :: modified) unchanged
        else merge xs ys added removed modified (x.path :: unchanged)
  in
  let added, removed, modified, unchanged = merge before after [] [] [] [] in
  { added; removed; modified; unchanged;
    added_count = List.length added; removed_count = List.length removed;
    modified_count = List.length modified; unchanged_count = List.length unchanged;
    size_delta }
