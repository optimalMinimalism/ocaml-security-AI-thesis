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
  initial_size : int64;
  final_size : int64;
  size_delta : int64;
}

let invalid message = invalid_arg ("Inventory: " ^ message)

let finite value =
  match classify_float value with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let validate_entry entry =
  let components = String.split_on_char '/' entry.path in
  if entry.path = ""
     || not (Filename.is_relative entry.path)
     || String.contains entry.path '\000'
     || List.exists (fun part -> part = "" || part = "." || part = "..") components
  then invalid ("percorso relativo non valido: " ^ entry.path);
  if Int64.compare entry.size 0L < 0 then
    invalid ("dimensione negativa: " ^ entry.path);
  if not (finite entry.mtime) then
    invalid ("mtime non finito: " ^ entry.path)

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
    invalid "la radice deve essere una directory e non un collegamento simbolico";
  let rec walk absolute relative acc =
    let names = Sys.readdir absolute in
    Array.fold_left
      (fun entries name ->
        let full_path = Filename.concat absolute name in
        let path = if relative = "" then name else relative ^ "/" ^ name in
        let stat = Unix.LargeFile.lstat full_path in
        match stat.Unix.LargeFile.st_kind with
        | Unix.S_DIR -> walk full_path path entries
        | Unix.S_REG ->
            { path; size = stat.Unix.LargeFile.st_size;
              mtime = stat.Unix.LargeFile.st_mtime } :: entries
        | _ -> entries)
      acc names
  in
  normalize (walk root "" [])

let entry_to_json entry =
  `Assoc [
    "path", `String entry.path;
    "size", `String (Int64.to_string entry.size);
    "mtime", `Float entry.mtime;
  ]

let save filename snapshot =
  let entries = normalize snapshot in
  let json = `Assoc [
    "version", `Int 1;
    "entries", `List (List.map entry_to_json entries);
  ] in
  let channel = open_out_bin filename in
  Fun.protect
    ~finally:(fun () -> close_out_noerr channel)
    (fun () ->
      Yojson.Basic.to_channel channel json;
      output_char channel '\n';
      flush channel)

let exact_fields expected fields =
  let actual = List.map fst fields |> List.sort String.compare in
  if actual <> List.sort String.compare expected then
    invalid "campi JSON mancanti, duplicati o sconosciuti"

let entry_of_json = function
  | `Assoc fields ->
      exact_fields ["path"; "size"; "mtime"] fields;
      let path = match List.assoc "path" fields with
        | `String value -> value
        | _ -> invalid "path deve essere una stringa"
      in
      let size = match List.assoc "size" fields with
        | `String value ->
            let parsed =
              try Int64.of_string value
              with Failure _ -> invalid "size non rappresentabile come int64"
            in
            if Int64.to_string parsed <> value then
              invalid "size deve essere una stringa decimale canonica";
            parsed
        | _ -> invalid "size deve essere una stringa decimale"
      in
      let mtime = match List.assoc "mtime" fields with
        | `Float value -> value
        | `Int value -> float_of_int value
        | _ -> invalid "mtime deve essere un numero"
      in
      { path; size; mtime }
  | _ -> invalid "voce JSON non valida"

let load filename =
  let channel = open_in_bin filename in
  let json = Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () -> Yojson.Basic.from_channel channel)
  in
  match json with
  | `Assoc fields ->
      exact_fields ["version"; "entries"] fields;
      if List.assoc "version" fields <> `Int 1 then
        invalid "versione JSON non supportata";
      (match List.assoc "entries" fields with
       | `List entries -> normalize (List.map entry_of_json entries)
       | _ -> invalid "entries deve essere un array")
  | _ -> invalid "inventario JSON non valido"

let total_size entries =
  List.fold_left
    (fun total entry ->
      if Int64.compare total (Int64.sub Int64.max_int entry.size) > 0 then
        invalid "dimensione totale superiore a Int64.max_int";
      Int64.add total entry.size)
    0L entries

let compare before after =
  let before = normalize before in
  let after = normalize after in
  let initial_size = total_size before in
  let final_size = total_size after in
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
          initial_size; final_size;
          size_delta = Int64.sub final_size initial_size }
    | a :: rest, [] ->
        merge rest [] added (a.path :: removed) modified unchanged
    | [], b :: rest ->
        merge [] rest (b.path :: added) removed modified unchanged
    | a :: left_rest, b :: right_rest ->
        let order = String.compare a.path b.path in
        if order < 0 then
          merge left_rest right added (a.path :: removed) modified unchanged
        else if order > 0 then
          merge left right_rest (b.path :: added) removed modified unchanged
        else if a.size <> b.size || a.mtime <> b.mtime then
          merge left_rest right_rest added removed (a.path :: modified) unchanged
        else
          merge left_rest right_rest added removed modified (a.path :: unchanged)
  in
  merge before after [] [] [] []
