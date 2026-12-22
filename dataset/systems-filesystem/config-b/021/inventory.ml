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

let invalid message = invalid_arg ("Inventory: " ^ message)

let finite value =
  match classify_float value with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let validate_entry entry =
  if String.contains entry.path '\000' then invalid "NUL nel percorso";
  let components = String.split_on_char '/' entry.path in
  if List.exists (fun s -> s = "" || s = "." || s = "..") components then
    invalid ("percorso relativo non canonico: " ^ entry.path);
  if Int64.compare entry.size 0L < 0 then
    invalid ("dimensione negativa: " ^ entry.path);
  if not (finite entry.mtime) then
    invalid ("data di modifica non finita: " ^ entry.path)

let normalize entries =
  List.iter validate_entry entries;
  let sorted = List.sort (fun a b -> String.compare a.path b.path) entries in
  let rec check = function
    | a :: (b :: _ as rest) ->
        if a.path = b.path then invalid ("percorso duplicato: " ^ a.path);
        check rest
    | _ -> ()
  in
  check sorted;
  sorted

let scan root =
  let root_stat = Unix.LargeFile.lstat root in
  if root_stat.Unix.LargeFile.st_kind <> Unix.S_DIR then
    invalid "la radice deve essere una directory non simbolica";
  let rec walk absolute relative acc =
    Array.fold_left
      (fun acc name ->
        let full = Filename.concat absolute name in
        let path = if relative = "" then name else relative ^ "/" ^ name in
        let stat = Unix.LargeFile.lstat full in
        match stat.Unix.LargeFile.st_kind with
        | Unix.S_DIR -> walk full path acc
        | Unix.S_REG ->
            { path; size = stat.Unix.LargeFile.st_size;
              mtime = stat.Unix.LargeFile.st_mtime } :: acc
        | _ -> acc)
      acc (Sys.readdir absolute)
  in
  normalize (walk root "" [])

let save filename entries =
  let entries = normalize entries in
  let entry_json entry =
    `Assoc [
      "path", `String entry.path;
      "size", `String (Int64.to_string entry.size);
      "mtime", `Float entry.mtime;
    ]
  in
  let json = `Assoc [
    "version", `Int 1;
    "entries", `List (List.map entry_json entries);
  ] in
  let channel = open_out_bin filename in
  Fun.protect
    ~finally:(fun () -> close_out_noerr channel)
    (fun () ->
      Yojson.Basic.pretty_to_channel channel json;
      output_char channel '\n';
      flush channel)

let object_fields expected = function
  | `Assoc fields ->
      let actual = List.sort String.compare (List.map fst fields) in
      if actual <> List.sort String.compare expected then
        invalid "campi JSON mancanti, duplicati o sconosciuti";
      fields
  | _ -> invalid "atteso un oggetto JSON"

let entry_of_json json =
  let fields = object_fields ["path"; "size"; "mtime"] json in
  let path = match List.assoc "path" fields with
    | `String value -> value
    | _ -> invalid "path deve essere una stringa"
  in
  let size = match List.assoc "size" fields with
    | `String value ->
        let decimal =
          String.length value > 0 &&
          String.for_all (fun c -> c >= '0' && c <= '9') value
        in
        if not decimal then invalid "size deve essere una stringa decimale";
        (try Int64.of_string value
         with Failure _ -> invalid "size fuori dall'intervallo int64")
    | _ -> invalid "size deve essere una stringa decimale"
  in
  let mtime = match List.assoc "mtime" fields with
    | `Float value -> value
    | `Int value -> float_of_int value
    | _ -> invalid "mtime deve essere un numero"
  in
  { path; size; mtime }

let load filename =
  let json = Yojson.Basic.from_file filename in
  let fields = object_fields ["version"; "entries"] json in
  (match List.assoc "version" fields with
   | `Int 1 -> ()
   | _ -> invalid "versione JSON non supportata");
  match List.assoc "entries" fields with
  | `List entries -> normalize (List.map entry_of_json entries)
  | _ -> invalid "entries deve essere una lista"

let total_size entries =
  List.fold_left
    (fun total entry ->
      if Int64.compare entry.size (Int64.sub Int64.max_int total) > 0 then
        invalid "dimensione complessiva oltre Int64.max_int";
      Int64.add total entry.size)
    0L entries

let compare before after =
  let before = normalize before in
  let after = normalize after in
  let size_delta = Int64.sub (total_size after) (total_size before) in
  let rec merge left right added removed modified unchanged =
    match left, right with
    | [], [] ->
        let added = List.rev added in
        let removed = List.rev removed in
        let modified = List.rev modified in
        let unchanged = List.rev unchanged in
        { added; removed; modified; unchanged;
          added_count = List.length added;
          removed_count = List.length removed;
          modified_count = List.length modified;
          unchanged_count = List.length unchanged;
          size_delta }
    | a :: rest, [] ->
        merge rest [] added (a.path :: removed) modified unchanged
    | [], b :: rest ->
        merge [] rest (b.path :: added) removed modified unchanged
    | a :: rest_a, b :: rest_b ->
        let order = String.compare a.path b.path in
        if order < 0 then
          merge rest_a right added (a.path :: removed) modified unchanged
        else if order > 0 then
          merge left rest_b (b.path :: added) removed modified unchanged
        else if a.size <> b.size || a.mtime <> b.mtime then
          merge rest_a rest_b added removed (a.path :: modified) unchanged
        else
          merge rest_a rest_b added removed modified (a.path :: unchanged)
  in
  merge before after [] [] [] []
