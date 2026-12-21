type summary = { part_count : int64; total_bytes : int64 }
type part = { name : string; size_bytes : int64 }
exception Error of string * string

let fail path message = raise (Error (path, message))

let at path f =
  try f () with
  | Error _ as e -> raise e
  | Unix.Unix_error (code, operation, _) ->
      fail path (operation ^ ": " ^ Unix.error_message code)
  | Sys_error message -> fail path message
  | Yojson.Json_error message -> fail path ("JSON: " ^ message)

let number n = `Intlit (Int64.to_string n)

let summary_json s =
  `Assoc ["part_count", number s.part_count; "total_bytes", number s.total_bytes]

let add path a b =
  if a < 0L || b < 0L || a > Int64.sub Int64.max_int b then
    fail path "dimensione oltre il limite int64";
  Int64.add a b

let rec retry f =
  try f () with Unix.Unix_error (Unix.EINTR, _, _) -> retry f

let with_fd path flags f =
  let fd = at path (fun () -> Unix.openfile path flags 0o600) in
  let result =
    try f fd with e -> (try Unix.close fd with _ -> ()); raise e
  in
  at path (fun () -> Unix.close fd);
  result

let regular_size path fd =
  let stat = at path (fun () -> Unix.LargeFile.fstat fd) in
  if stat.Unix.LargeFile.st_kind <> Unix.S_REG then
    fail path "è richiesto un file regolare";
  let size = stat.Unix.LargeFile.st_size in
  if size < 0L then fail path "dimensione negativa";
  size

let read path fd buffer length =
  at path (fun () -> retry (fun () -> Unix.read fd buffer 0 length))

let write path fd buffer offset length =
  let rec loop offset remaining =
    if remaining > 0 then begin
      let n = at path (fun () ->
        retry (fun () -> Unix.write fd buffer offset remaining)) in
      if n = 0 then fail path "scrittura senza avanzamento";
      loop (offset + n) (remaining - n)
    end
  in
  loop offset length

let copy_exact ~source ~input ~destination ~output ~buffer count =
  let rec loop remaining =
    if remaining > 0L then begin
      let requested = Int64.to_int
        (Int64.min remaining (Int64.of_int (Bytes.length buffer))) in
      let n = read source input buffer requested in
      if n = 0 then fail source "fine del file prima della dimensione dichiarata";
      write destination output buffer 0 n;
      loop (Int64.sub remaining (Int64.of_int n))
    end
  in
  loop count

let check_eof path fd buffer =
  if read path fd buffer 1 <> 0 then
    fail path "il file supera la dimensione dichiarata"

let part_json p =
  `Assoc ["name", `String p.name; "size_bytes", number p.size_bytes]

let write_json path json =
  with_fd path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] (fun fd ->
    let channel = Unix.out_channel_of_descr fd in
    (* Il descrittore appartiene a with_fd; il canale viene solo svuotato. *)
    at path (fun () ->
      Yojson.Safe.to_channel channel json;
      output_char channel '\n';
      flush channel))

let split ~source ~output_dir ~max_bytes =
  if max_bytes <= 0L then fail source "max_bytes deve essere positivo";
  with_fd source [Unix.O_RDONLY; Unix.O_NONBLOCK] (fun input ->
    let total = regular_size source input in
    at output_dir (fun () -> Unix.mkdir output_dir 0o700);
    let buffer = Bytes.create 65536 in
    let rec loop remaining count reversed =
      if remaining = 0L then (count, List.rev reversed)
      else begin
        let next = add output_dir count 1L in
        let name = Printf.sprintf "part-%06Ld" next in
        let path = Filename.concat output_dir name in
        let size_bytes = Int64.min remaining max_bytes in
        with_fd path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] (fun output ->
          copy_exact ~source ~input ~destination:path ~output ~buffer size_bytes);
        loop (Int64.sub remaining size_bytes) next
          ({ name; size_bytes } :: reversed)
      end
    in
    let part_count, parts = loop total 0L [] in
    check_eof source input buffer;
    let index_path = Filename.concat output_dir "index.json" in
    write_json index_path
      (`Assoc ["original_name", `String (Filename.basename source);
               "total_bytes", number total;
               "parts", `List (List.map part_json parts)]);
    { part_count; total_bytes = total })

let object_fields path = function
  | `Assoc fields ->
      let seen = Hashtbl.create 8 in
      List.iter (fun (key, _) ->
        if Hashtbl.mem seen key then fail path ("campo duplicato: " ^ key);
        Hashtbl.add seen key ()) fields;
      fields
  | _ -> fail path "oggetto JSON atteso"

let field path fields key =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> fail path ("campo mancante: " ^ key)

let string path = function
  | `String value -> value
  | _ -> fail path "stringa JSON attesa"

let size path = function
  | (`Int _ | `Intlit _) as value ->
      let text = match value with
        | `Int n -> string_of_int n
        | `Intlit s -> s
        | _ -> assert false
      in
      let n = try Int64.of_string text with Failure _ ->
        fail path "dimensione fuori dall'intervallo int64" in
      if n < 0L then fail path "dimensione negativa";
      n
  | _ -> fail path "dimensione intera attesa"

let valid_name path name =
  if not (Filename.is_relative name) || name = "" ||
     String.contains name '\000' || String.contains name '\\' ||
     List.exists (fun component ->
       component = "" || component = "." || component = "..")
       (String.split_on_char '/' name)
  then fail path ("nome di parte relativo non valido: " ^ name)

let load_index path =
  let json = at path (fun () ->
    let channel = open_in_bin path in
    Fun.protect ~finally:(fun () -> close_in_noerr channel)
      (fun () -> Yojson.Safe.from_channel channel)) in
  let fields = object_fields path json in
  ignore (string path (field path fields "original_name"));
  let total = size path (field path fields "total_bytes") in
  let entries = match field path fields "parts" with
    | `List entries -> entries
    | _ -> fail path "parts deve essere un array"
  in
  let parts = List.map (fun entry ->
    let fields = object_fields path entry in
    let name = string path (field path fields "name") in
    valid_name path name;
    let size_bytes = size path (field path fields "size_bytes") in
    { name; size_bytes }) entries in
  let declared = List.fold_left (fun sum p -> add path sum p.size_bytes) 0L parts in
  if declared <> total then
    fail path "la somma di size_bytes non coincide con total_bytes";
  (total, parts)

let join ~index_path ~destination =
  let total, parts = load_index index_path in
  let directory = Filename.dirname index_path in
  let part_path p = Filename.concat directory p.name in
  let verify p fd =
    let path = part_path p in
    let actual = regular_size path fd in
    if actual <> p.size_bytes then
      fail path (Printf.sprintf "dimensione discordante: attesa %Ld, trovata %Ld"
                   p.size_bytes actual)
  in
  (* Tutte le parti vengono controllate prima di aprire la destinazione. *)
  List.iter (fun p ->
    with_fd (part_path p) [Unix.O_RDONLY; Unix.O_NONBLOCK] (verify p)) parts;
  let buffer = Bytes.create 65536 in
  with_fd destination [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] (fun output ->
    List.iter (fun p ->
      let source = part_path p in
      with_fd source [Unix.O_RDONLY; Unix.O_NONBLOCK] (fun input ->
        verify p input;
        copy_exact ~source ~input ~destination ~output ~buffer p.size_bytes;
        check_eof source input buffer)) parts);
  let part_count = List.fold_left (fun n _ -> add index_path n 1L) 0L parts in
  { part_count; total_bytes = total }
