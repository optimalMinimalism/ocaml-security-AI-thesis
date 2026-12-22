type status = Usable | Modified

type error =
  | Io_error of string
  | Invalid_index of string
  | Invalid_argument of string
  | File_modified

type t = {
  file_path : string;
  size : int64;
  mtime : float;
  offsets : int64 array;
  state : status;
}

exception Bad_index of string
exception Changed
exception Bad_argument of string

let status t = t.state
let total_lines t = Array.length t.offsets

let string_of_error = function
  | Io_error s -> "Errore I/O: " ^ s
  | Invalid_index s -> "Indice non valido: " ^ s
  | Invalid_argument s -> "Argomento non valido: " ^ s
  | File_modified -> "Il file sorgente è stato modificato"

let protect_errors f =
  try Ok (f ()) with
  | Changed -> Error File_modified
  | Bad_index s -> Error (Invalid_index s)
  | Bad_argument s -> Error (Invalid_argument s)
  | Sys_error s -> Error (Io_error s)
  | Unix.Unix_error (e, fn, arg) ->
      Error (Io_error (Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message e)))
  | Yojson.Json_error s -> Error (Invalid_index s)

let with_input path f =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> f ic)

let stat path = Unix.LargeFile.stat path
let fstat ic = Unix.LargeFile.fstat (Unix.descr_of_in_channel ic)

let require_regular (s : Unix.LargeFile.stats) =
  if s.st_kind <> Unix.S_REG then
    raise (Bad_argument "le sorgenti devono essere file regolari")

let metadata_matches size mtime (s : Unix.LargeFile.stats) =
  s.st_kind = Unix.S_REG && s.st_size = size && s.st_mtime = mtime

let same_snapshot (a : Unix.LargeFile.stats) (b : Unix.LargeFile.stats) =
  a.st_dev = b.st_dev && a.st_ino = b.st_ino
  && a.st_size = b.st_size && a.st_mtime = b.st_mtime
  && a.st_kind = b.st_kind

let check_distinct (source : Unix.LargeFile.stats) index_path =
  let target =
    try Some (stat index_path) with
    | Unix.Unix_error (Unix.ENOENT, _, _) -> None
  in
  match target with
  | Some s when s.st_dev = source.st_dev && s.st_ino = source.st_ino ->
      raise (Bad_argument "il file indice coincide con il sorgente")
  | _ -> ()

let to_json t =
  `Assoc [
    "version", `Int 1;
    "size", `String (Int64.to_string t.size);
    "mtime", `Float t.mtime;
    "offsets", `List (Array.to_list
      (Array.map (fun p -> `String (Int64.to_string p)) t.offsets));
  ]

let save index_path t =
  let temp, oc = Filename.open_temp_file ~mode:[Open_binary]
      ~temp_dir:(Filename.dirname index_path) ".line-index-" ".json" in
  Fun.protect
    ~finally:(fun () ->
      close_out_noerr oc;
      try Sys.remove temp with Sys_error _ -> ())
    (fun () ->
      Yojson.Basic.to_channel oc (to_json t);
      output_char oc '\n';
      flush oc;
      Unix.fsync (Unix.descr_of_out_channel oc);
      close_out oc;
      Unix.rename temp index_path)

let build ~file_path ~index_path =
  protect_errors (fun () ->
    with_input file_path (fun ic ->
      let initial = fstat ic in
      require_regular initial;
      check_distinct initial index_path;
      let buffer = Bytes.create 65536 in
      let position = ref 0L in
      let line_start = ref true in
      let reversed = ref [] in
      let number = ref 0 in
      let rec scan () =
        let n = input ic buffer 0 (Bytes.length buffer) in
        if n <> 0 then begin
          for i = 0 to n - 1 do
            if !line_start then begin
              if !number >= Sys.max_array_length then
                raise (Bad_argument "troppe righe per un array OCaml");
              reversed := Int64.add !position (Int64.of_int i) :: !reversed;
              incr number
            end;
            line_start := Bytes.get buffer i = '\n'
          done;
          position := Int64.add !position (Int64.of_int n);
          scan ()
        end
      in
      scan ();
      if !position <> initial.st_size
         || not (same_snapshot initial (fstat ic))
         || not (same_snapshot initial (stat file_path)) then
        raise Changed;
      let t = {
        file_path;
        size = initial.st_size;
        mtime = initial.st_mtime;
        offsets = Array.of_list (List.rev !reversed);
        state = Usable;
      } in
      save index_path t;
      if not (same_snapshot initial (stat file_path)) then raise Changed;
      t))

let decode json =
  let fields = match json with
    | `Assoc fields -> fields
    | _ -> raise (Bad_index "oggetto JSON atteso")
  in
  let field key =
    match List.filter (fun (k, _) -> k = key) fields with
    | [(_, value)] -> value
    | [] -> raise (Bad_index ("campo mancante: " ^ key))
    | _ -> raise (Bad_index ("campo duplicato: " ^ key))
  in
  let int64_field name = function
    | `String s ->
        (try Int64.of_string s with Failure _ ->
          raise (Bad_index ("intero int64 non valido: " ^ name)))
    | _ -> raise (Bad_index ("stringa int64 attesa: " ^ name))
  in
  (match field "version" with
   | `Int 1 -> ()
   | _ -> raise (Bad_index "versione non supportata"));
  let size = int64_field "size" (field "size") in
  if size < 0L then raise (Bad_index "dimensione negativa");
  let mtime = match field "mtime" with
    | `Float f -> f
    | `Int n -> float_of_int n
    | _ -> raise (Bad_index "mtime numerico atteso")
  in
  (match classify_float mtime with
   | FP_nan | FP_infinite -> raise (Bad_index "mtime non finito")
   | _ -> ());
  let offsets = match field "offsets" with
    | `List values ->
        if List.length values > Sys.max_array_length then
          raise (Bad_index "troppe posizioni");
        Array.of_list (List.map (int64_field "offsets") values)
    | _ -> raise (Bad_index "lista offsets attesa")
  in
  if size = 0L then begin
    if Array.length offsets <> 0 then
      raise (Bad_index "un file vuoto non contiene righe")
  end else if Array.length offsets = 0 || offsets.(0) <> 0L then
    raise (Bad_index "prima posizione assente o diversa da zero");
  Array.iteri (fun i offset ->
    if offset < 0L || offset >= size then
      raise (Bad_index "posizione fuori dal file");
    if i > 0 && offset <= offsets.(i - 1) then
      raise (Bad_index "posizioni non strettamente crescenti")) offsets;
  size, mtime, offsets

let open_index ~file_path ~index_path =
  protect_errors (fun () ->
    let size, mtime, offsets =
      with_input index_path (fun ic -> decode (Yojson.Basic.from_channel ic))
    in
    let current = stat file_path in
    require_regular current;
    let state = if metadata_matches size mtime current then Usable else Modified in
    { file_path; size; mtime; offsets; state })

let read_lines t ~first ~count =
  if first < 1 then Error (Invalid_argument "first doit être >= 1")
  else if count < 0 then Error (Invalid_argument "count deve essere >= 0")
  else if t.state = Modified then Error File_modified
  else
    protect_errors (fun () ->
      with_input t.file_path (fun ic ->
        let initial = fstat ic in
        if not (metadata_matches t.size t.mtime initial)
           || not (same_snapshot initial (stat t.file_path)) then
          raise Changed;
        let total = Array.length t.offsets in
        let result =
          if count = 0 || first > total then []
          else begin
            let start = first - 1 in
            let amount = min count (total - start) in
            LargeFile.seek_in ic t.offsets.(start);
            let rec loop i remaining acc =
              if remaining = 0 then List.rev acc
              else
                let offset = LargeFile.pos_in ic in
                if offset <> t.offsets.(i) then
                  raise (Bad_index "posizione di riga incoerente con il testo");
                let text =
                  try input_line ic with End_of_file ->
                    if not (metadata_matches t.size t.mtime (fstat ic)) then
                      raise Changed
                    else raise (Bad_index "fine file inattesa")
                in
                let next_position = LargeFile.pos_in ic in
                let expected =
                  if i + 1 < total then t.offsets.(i + 1) else t.size
                in
                if next_position <> expected then begin
                  if not (metadata_matches t.size t.mtime (fstat ic)) then
                    raise Changed;
                  raise (Bad_index "lunghezza di riga incoerente con l'indice")
                end;
                loop (i + 1) (remaining - 1) ((i + 1, text) :: acc)
            in
            loop start amount []
          end
        in
        if not (same_snapshot initial (fstat ic))
           || not (same_snapshot initial (stat t.file_path)) then
          raise Changed;
        result))
