type summary = { part_count : int; total_bytes : int64 }
type part = { name : string; size_bytes : int64 }
exception Error of string * string

let fail path message = raise (Error (path, message))

let at path f =
  try f () with
  | Unix.Unix_error (e, operation, _) ->
      fail path (operation ^ ": " ^ Unix.error_message e)
  | Sys_error message -> fail path message

let with_fd path flags f =
  let fd = at path (fun () -> Unix.openfile path flags 0o666) in
  match f fd with
  | result -> at path (fun () -> Unix.close fd); result
  | exception e -> (try Unix.close fd with _ -> ()); raise e

let rec read fd buffer offset length =
  try Unix.read fd buffer offset length with
  | Unix.Unix_error (Unix.EINTR, _, _) -> read fd buffer offset length

let rec write fd buffer offset length =
  try Unix.write fd buffer offset length with
  | Unix.Unix_error (Unix.EINTR, _, _) -> write fd buffer offset length

let write_all path fd buffer length =
  let rec loop offset =
    if offset < length then begin
      let n = at path (fun () -> write fd buffer offset (length - offset)) in
      if n = 0 then fail path "scrittura senza avanzamento";
      loop (offset + n)
    end
  in
  loop 0

let copy_exact ~source ~destination input output buffer amount =
  let rec loop remaining =
    if remaining > 0L then begin
      let wanted =
        Int64.to_int (Int64.min remaining (Int64.of_int (Bytes.length buffer)))
      in
      let n = at source (fun () -> read input buffer 0 wanted) in
      if n = 0 then fail source "fine del file prima della dimensione dichiarata";
      write_all destination output buffer n;
      loop (Int64.sub remaining (Int64.of_int n))
    end
  in
  loop amount

let regular_size path fd =
  let st = at path (fun () -> Unix.LargeFile.fstat fd) in
  if st.Unix.LargeFile.st_kind <> Unix.S_REG then
    fail path "non è un file regolare";
  if st.Unix.LargeFile.st_size < 0L then fail path "dimensione negativa";
  st.Unix.LargeFile.st_size

let integer n = `Intlit (Int64.to_string n)

let summary_to_json s =
  `Assoc ["part_count", `Int s.part_count; "total_bytes", integer s.total_bytes]

let part_to_json p =
  `Assoc ["name", `String p.name; "size_bytes", integer p.size_bytes]

let write_json path json =
  with_fd path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] (fun fd ->
    let buffer = Bytes.of_string (Yojson.Safe.to_string json ^ "\n") in
    write_all path fd buffer (Bytes.length buffer))

let split ~source ~output_dir ~max_bytes =
  if max_bytes <= 0L then fail output_dir "la dimensione massima deve essere positiva";
  with_fd source [Unix.O_RDONLY; Unix.O_NONBLOCK] (fun input ->
    let total_bytes = regular_size source input in
    at output_dir (fun () -> Unix.mkdir output_dir 0o777);
    let buffer = Bytes.create 65536 in
    let rec loop remaining count reversed =
      if remaining = 0L then (count, List.rev reversed)
      else begin
        if count = max_int then fail output_dir "troppe parti";
        let count = count + 1 in
        let name = Printf.sprintf "part-%06d" count in
        let size_bytes = Int64.min remaining max_bytes in
        let destination = Filename.concat output_dir name in
        with_fd destination [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL]
          (fun output ->
            copy_exact ~source ~destination input output buffer size_bytes);
        loop (Int64.sub remaining size_bytes) count
          ({ name; size_bytes } :: reversed)
      end
    in
    let part_count, parts = loop total_bytes 0 [] in
    let index = `Assoc [
      "original_name", `String (Filename.basename source);
      "total_bytes", integer total_bytes;
      "parts", `List (List.map part_to_json parts)
    ] in
    write_json (Filename.concat output_dir "index.json") index;
    { part_count; total_bytes })

let object_fields path = function
  | `Assoc fields ->
      let seen = Hashtbl.create 8 in
      List.iter (fun (key, _) ->
        if Hashtbl.mem seen key then fail path ("campo duplicato: " ^ key);
        Hashtbl.add seen key ()) fields;
      fields
  | _ -> fail path "atteso un oggetto JSON"

let field path fields key =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> fail path ("campo mancante: " ^ key)

let string_field path fields key =
  match field path fields key with
  | `String value -> value
  | _ -> fail path ("campo non testuale: " ^ key)

let size_field path fields key =
  let value = match field path fields key with
    | `Int n -> Int64.of_int n
    | `Intlit text ->
        (try Int64.of_string text with Failure _ ->
          fail path ("intero fuori intervallo: " ^ key))
    | _ -> fail path ("atteso intero: " ^ key)
  in
  if value < 0L then fail path ("dimensione negativa: " ^ key);
  value

let valid_relative_name name =
  name <> "" && Filename.is_relative name &&
  not (String.contains name '\000') &&
  List.for_all (fun component ->
    component <> "" && component <> "." && component <> "..")
    (String.split_on_char '/' name)

let load_index path =
  let json =
    try at path (fun () -> Yojson.Safe.from_file path) with
    | Yojson.Json_error message -> fail path ("JSON non valido: " ^ message)
  in
  let fields = object_fields path json in
  ignore (string_field path fields "original_name");
  let total_bytes = size_field path fields "total_bytes" in
  let parts = match field path fields "parts" with
    | `List values -> List.map (fun value ->
        let fields = object_fields path value in
        let name = string_field path fields "name" in
        if not (valid_relative_name name) then
          fail path ("nome relativo non valido: " ^ name);
        let size_bytes = size_field path fields "size_bytes" in
        { name; size_bytes }) values
    | _ -> fail path "parts deve essere un array"
  in
  let sum = List.fold_left (fun sum part ->
    if part.size_bytes > Int64.sub Int64.max_int sum then
      fail path "somma delle dimensioni fuori intervallo";
    Int64.add sum part.size_bytes) 0L parts
  in
  if sum <> total_bytes then
    fail path "la somma delle dimensioni non coincide con total_bytes";
  (parts, total_bytes)

let check_size path fd expected =
  let actual = regular_size path fd in
  if actual <> expected then
    fail path (Printf.sprintf "dimensione discordante: dichiarata %Ld, effettiva %Ld"
      expected actual)

let join ~index_path ~output =
  let parts, total_bytes = load_index index_path in
  let directory = Filename.dirname index_path in
  let part_path p = Filename.concat directory p.name in
  (* Complete preflight before opening the destination. *)
  List.iter (fun p ->
    let path = part_path p in
    with_fd path [Unix.O_RDONLY; Unix.O_NONBLOCK] (fun fd ->
      check_size path fd p.size_bytes)) parts;
  let buffer = Bytes.create 65536 in
  with_fd output [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] (fun destination ->
    List.iter (fun p ->
      let source = part_path p in
      with_fd source [Unix.O_RDONLY; Unix.O_NONBLOCK] (fun input ->
        check_size source input p.size_bytes;
        copy_exact ~source ~destination:output input destination buffer p.size_bytes))
      parts);
  { part_count = List.length parts; total_bytes }
