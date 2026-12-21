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

let valid_path path =
  path <> "" && Filename.is_relative path
  && List.for_all
       (fun part -> part <> "" && part <> "." && part <> "..")
       (String.split_on_char '/' path)

let normalize entries =
  let sorted = List.sort (fun a b -> String.compare a.path b.path) entries in
  let rec check previous = function
    | [] -> ()
    | e :: rest ->
        if not (valid_path e.path) then invalid_arg "Inventory: invalid relative path";
        if Int64.compare e.size 0L < 0 then invalid_arg "Inventory: negative size";
        if not (Float.is_finite e.mtime) then invalid_arg "Inventory: invalid modification time";
        (match previous with
         | Some p when p = e.path -> invalid_arg "Inventory: duplicate path"
         | _ -> ());
        check (Some e.path) rest
  in
  check None sorted;
  sorted

let scan root =
  let root_stat = Unix.LargeFile.lstat root in
  if root_stat.Unix.LargeFile.st_kind <> Unix.S_DIR then
    invalid_arg "Inventory.scan: root is not a directory";
  let rec walk relative acc =
    let directory = if relative = "" then root else Filename.concat root relative in
    let handle = Unix.opendir directory in
    Fun.protect
      ~finally:(fun () -> Unix.closedir handle)
      (fun () ->
        let rec loop acc =
          match Unix.readdir handle with
          | name ->
              if name = "." || name = ".." then loop acc
              else
                let path = if relative = "" then name else Filename.concat relative name in
                let full_path = Filename.concat root path in
                let stat = Unix.LargeFile.lstat full_path in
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

let save filename snapshot =
  let entries = normalize snapshot in
  let json =
    `List (List.map (fun e ->
      `Assoc [ ("path", `String e.path);
               ("size", `String (Int64.to_string e.size));
               ("mtime", `Float e.mtime) ]) entries)
  in
  Yojson.Basic.to_file filename json

let load filename =
  let invalid () = invalid_arg "Inventory.load: invalid snapshot JSON" in
  let parse_entry = function
    | `Assoc fields ->
        let get key =
          match List.filter (fun (name, _) -> name = key) fields with
          | [(_, value)] -> value
          | _ -> invalid ()
        in
        let path = match get "path" with `String s -> s | _ -> invalid () in
        let size =
          match get "size" with
          | `String s -> (try Int64.of_string s with Failure _ -> invalid ())
          | _ -> invalid ()
        in
        let mtime =
          match get "mtime" with
          | `Float f -> f
          | `Int i -> float_of_int i
          | _ -> invalid ()
        in
        { path; size; mtime }
    | _ -> invalid ()
  in
  match Yojson.Basic.from_file filename with
  | `List entries -> normalize (List.map parse_entry entries)
  | _ -> invalid ()

let checked_add a b =
  if Int64.compare b (Int64.sub Int64.max_int a) > 0 then
    invalid_arg "Inventory.compare: total size exceeds int64";
  Int64.add a b

let total entries = List.fold_left (fun sum e -> checked_add sum e.size) 0L entries

let compare initial final =
  let initial = normalize initial and final = normalize final in
  let size_delta = Int64.sub (total final) (total initial) in
  let rec merge old_entries new_entries added removed modified unchanged =
    match old_entries, new_entries with
    | [], [] ->
        let added = List.rev added and removed = List.rev removed
        and modified = List.rev modified and unchanged = List.rev unchanged in
        { added; removed; modified; unchanged;
          added_count = List.length added; removed_count = List.length removed;
          modified_count = List.length modified; unchanged_count = List.length unchanged;
          size_delta }
    | [], e :: rest -> merge [] rest (e.path :: added) removed modified unchanged
    | e :: rest, [] -> merge rest [] added (e.path :: removed) modified unchanged
    | old_e :: old_rest, new_e :: new_rest ->
        let order = String.compare old_e.path new_e.path in
        if order < 0 then
          merge old_rest new_entries added (old_e.path :: removed) modified unchanged
        else if order > 0 then
          merge old_entries new_rest (new_e.path :: added) removed modified unchanged
        else if old_e.size <> new_e.size || old_e.mtime <> new_e.mtime then
          merge old_rest new_rest added removed (old_e.path :: modified) unchanged
        else
          merge old_rest new_rest added removed modified (old_e.path :: unchanged)
  in
  merge initial final [] [] [] []
