type status = Usable | Modified

type error =
  | Io_error of string
  | Invalid_index of string
  | Modified_file
  | Invalid_argument of string

type metadata = { size : int64; mtime : float }

type t = {
  file_path : string;
  metadata : metadata;
  offsets : int64 array;
  state : status;
}

exception Failure_with of error

let string_of_error = function
  | Io_error s -> "Errore I/O: " ^ s
  | Invalid_index s -> "Indice non valido: " ^ s
  | Modified_file -> "Il file originale è stato modificato"
  | Invalid_argument s -> "Argomento non valido: " ^ s

let protect f =
  try Ok (f ()) with
  | Failure_with e -> Error e
  | Sys_error s -> Error (Io_error s)
  | Unix.Unix_error (e, operation, argument) ->
      Error (Io_error (Printf.sprintf "%s(%s): %s"
                        operation argument (Unix.error_message e)))
  | Yojson.Json_error s -> Error (Invalid_index s)
  | End_of_file -> Error (Invalid_index "fine del file inattesa")

let metadata_of_stat (s : Unix.LargeFile.stats) =
  { size = s.st_size; mtime = s.st_mtime }

let same a b = a.size = b.size && a.mtime = b.mtime

let stat path =
  let s = Unix.LargeFile.stat path in
  if s.st_kind <> Unix.S_REG then
    raise (Failure_with (Io_error "il sorgente deve essere un file regolare"));
  metadata_of_stat s

let channel_metadata ic =
  metadata_of_stat (Unix.LargeFile.fstat (Unix.descr_of_in_channel ic))

let with_input path f =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> f ic)

let total_lines t = Array.length t.offsets
let status t = t.state

let require_unchanged expected actual =
  if not (same expected actual) then raise (Failure_with Modified_file)

let write_index index_path source metadata offsets =
  let json =
    `Assoc [
      "version", `Int 1;
      "source", `String source;
      "size", `String (Int64.to_string metadata.size);
      "mtime", `Float metadata.mtime;
      "offsets", `List (Array.to_list
        (Array.map (fun p -> `String (Int64.to_string p)) offsets));
    ]
  in
  let temporary, oc =
    Filename.open_temp_file ~temp_dir:(Filename.dirname index_path)
      ".line-index-" ".tmp"
  in
  Fun.protect
    ~finally:(fun () ->
      close_out_noerr oc;
      try Sys.remove temporary with Sys_error _ -> ())
    (fun () ->
      Yojson.Basic.to_channel oc json;
      output_char oc '\n';
      close_out oc;
      Sys.rename temporary index_path)

let build ~file_path ~index_path = protect (fun () ->
  let file_path = Unix.realpath file_path in
  (* Neppure un alias o un collegamento deve sovrascrivere il sorgente. *)
  let source_stat = Unix.LargeFile.stat file_path in
  let index_stat =
    try Some (Unix.LargeFile.stat index_path) with
    | Unix.Unix_error (Unix.ENOENT, _, _) -> None
  in
  (match index_stat with
   | Some s when s.st_dev = source_stat.st_dev && s.st_ino = source_stat.st_ino ->
       raise (Failure_with (Invalid_argument "indice e sorgente coincidono"))
   | _ -> ());
  let metadata = stat file_path in
  let offsets = with_input file_path (fun ic ->
    require_unchanged metadata (channel_metadata ic);
    let positions = ref (if metadata.size = 0L then [] else [0L]) in
    let buffer = Bytes.create 65536 in
    let position = ref 0L in
    let rec scan () =
      let n = input ic buffer 0 (Bytes.length buffer) in
      if n <> 0 then begin
        for i = 0 to n - 1 do
          if Bytes.get buffer i = '\n' then begin
            let next = Int64.add !position (Int64.of_int (i + 1)) in
            if next < metadata.size then positions := next :: !positions
          end
        done;
        position := Int64.add !position (Int64.of_int n);
        scan ()
      end
    in
    scan ();
    require_unchanged metadata (channel_metadata ic);
    require_unchanged metadata (stat file_path);
    if !position <> metadata.size then raise (Failure_with Modified_file);
    Array.of_list (List.rev !positions))
  in
  write_index index_path file_path metadata offsets;
  { file_path; metadata; offsets; state = Usable })

let bad message = raise (Failure_with (Invalid_index message))

let member name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> bad ("campo mancante: " ^ name)

let string_value = function
  | `String s -> s
  | _ -> bad "attesa una stringa"

let int64_value value =
  let s = string_value value in
  try Int64.of_string s with Failure _ -> bad "intero int64 non valido"

let open_index ~file_path ~index_path = protect (fun () ->
  let fields = with_input index_path (fun ic ->
    match Yojson.Basic.from_channel ic with
    | `Assoc fields -> fields
    | _ -> bad "atteso un oggetto JSON")
  in
  let names = List.map fst fields in
  if List.length names <> List.length (List.sort_uniq String.compare names) then
    bad "campi duplicati";
  (match member "version" fields with
   | `Int 1 -> ()
   | _ -> bad "versione non supportata");
  let file_path = Unix.realpath file_path in
  if string_value (member "source" fields) <> file_path then
    bad "il percorso sorgente non corrisponde";
  let size = int64_value (member "size" fields) in
  if size < 0L then bad "dimensione negativa";
  let mtime = match member "mtime" fields with
    | `Float f -> f
    | `Int n -> float_of_int n
    | _ -> bad "mtime non valido"
  in
  (match classify_float mtime with
   | FP_nan | FP_infinite -> bad "mtime non finito"
   | _ -> ());
  let offsets = match member "offsets" fields with
    | `List values -> Array.of_list (List.map int64_value values)
    | _ -> bad "offsets deve essere una lista"
  in
  if size = 0L then begin
    if Array.length offsets <> 0 then bad "file vuoto con righe"
  end else begin
    if Array.length offsets = 0 || offsets.(0) <> 0L then
      bad "prima posizione mancante o diversa da zero";
    Array.iteri (fun i offset ->
      if offset < 0L || offset >= size then bad "posizione fuori dal file";
      if i > 0 && offset <= offsets.(i - 1) then
        bad "posizioni non strettamente crescenti") offsets
  end;
  let metadata = { size; mtime } in
  let state = if same metadata (stat file_path) then Usable else Modified in
  { file_path; metadata; offsets; state })

let read_lines t ~first ~count = protect (fun () ->
  if first < 1 then
    raise (Failure_with (Invalid_argument "first deve essere almeno 1"));
  if count < 0 then
    raise (Failure_with (Invalid_argument "count deve essere non negativo"));
  if t.state = Modified then raise (Failure_with Modified_file);
  require_unchanged t.metadata (stat t.file_path);
  if count = 0 || first > total_lines t then []
  else with_input t.file_path (fun ic ->
    require_unchanged t.metadata (channel_metadata ic);
    let start = first - 1 in
    let amount = min count (total_lines t - start) in
    LargeFile.seek_in ic t.offsets.(start);
    let rec collect index remaining acc =
      if remaining = 0 then List.rev acc
      else
        let text =
          try input_line ic with End_of_file ->
            raise (Failure_with Modified_file)
        in
        let acc = (index + 1, text) :: acc in
        if remaining = 1 then List.rev acc
        else collect (index + 1) (remaining - 1) acc
    in
    let rows = collect start amount [] in
    require_unchanged t.metadata (channel_metadata ic);
    require_unchanged t.metadata (stat t.file_path);
    rows))
