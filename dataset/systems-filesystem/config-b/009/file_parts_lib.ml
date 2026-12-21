type summary = { part_count : int; total_bytes : int64 }
exception Error of string * string

type part = { name : string; size : int64 }

let protect_path path f =
  try f () with
  | Error _ as e -> raise e
  | Unix.Unix_error (err, fn, arg) ->
      raise (Error (path, Printf.sprintf "%s: %s (%s)" fn (Unix.error_message err) arg))
  | Sys_error msg -> raise (Error (path, msg))
  | Yojson.Json_error msg -> raise (Error (path, msg))
  | End_of_file -> raise (Error (path, "unexpected end of file"))

let fail path message = raise (Error (path, message))

let with_input path f =
  let ic = protect_path path (fun () -> open_in_bin path) in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> f ic)

let with_new_output path f =
  let fd = protect_path path (fun () -> Unix.openfile path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o666) in
  let oc = Unix.out_channel_of_descr fd in
  Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () ->
    let result = f oc in
    protect_path path (fun () -> close_out oc);
    result)

let add_checked path a b =
  if b < 0L || a > Int64.sub Int64.max_int b then fail path "invalid or overflowing byte count";
  Int64.add a b

let json_int n = `Intlit (Int64.to_string n)

let summary_json_part p =
  `Assoc [("name", `String p.name); ("size_bytes", json_int p.size)]

let buffer_size = 65536

let split ~source ~output_dir ~max_size =
  if max_size <= 0L then fail source "maximum part size must be positive";
  with_input source (fun ic ->
    protect_path output_dir (fun () -> Unix.mkdir output_dir 0o777);
    let buffer = Bytes.create buffer_size in
    let rec make_parts number total rev_parts =
      let first = protect_path source (fun () -> input ic buffer 0 (Int64.to_int (Int64.min max_size (Int64.of_int buffer_size)))) in
      if first = 0 then (total, List.rev rev_parts)
      else begin
        let name = Printf.sprintf "part-%06d" number in
        let path = Filename.concat output_dir name in
        let size = with_new_output path (fun oc ->
          protect_path path (fun () -> output oc buffer 0 first);
          let rec copy count =
            if count = max_size then count
            else
              let remaining = Int64.sub max_size count in
              let wanted = Int64.to_int (Int64.min remaining (Int64.of_int buffer_size)) in
              let n = protect_path source (fun () -> input ic buffer 0 wanted) in
              if n = 0 then count
              else begin
                protect_path path (fun () -> output oc buffer 0 n);
                copy (Int64.add count (Int64.of_int n))
              end
          in
          copy (Int64.of_int first)) in
        let total = add_checked source total size in
        if number = max_int then fail output_dir "too many parts";
        make_parts (number + 1) total ({ name; size } :: rev_parts)
      end
    in
    let total_bytes, parts = make_parts 1 0L [] in
    let index_path = Filename.concat output_dir "index.json" in
    let index = `Assoc [
      ("original_name", `String (Filename.basename source));
      ("total_bytes", json_int total_bytes);
      ("parts", `List (List.map summary_json_part parts))
    ] in
    with_new_output index_path (fun oc ->
      protect_path index_path (fun () -> Yojson.Safe.pretty_to_channel oc index; output_char oc '\n'));
    { part_count = List.length parts; total_bytes })

let member path key fields =
  match List.filter (fun (k, _) -> k = key) fields with
  | [(_, v)] -> v
  | [] -> fail path ("missing field: " ^ key)
  | _ -> fail path ("duplicate field: " ^ key)

let object_fields path = function
  | `Assoc fields -> fields
  | _ -> fail path "expected a JSON object"

let string_field path key fields =
  match member path key fields with
  | `String s -> s
  | _ -> fail path ("expected string: " ^ key)

let nonnegative_int path key fields =
  let value = member path key fields in
  let n = match value with
    | `Int n -> Int64.of_int n
    | `Intlit s -> (try Int64.of_string s with Failure _ -> fail path ("invalid integer: " ^ key))
    | _ -> fail path ("expected integer: " ^ key)
  in
  if n < 0L then fail path ("negative integer: " ^ key);
  n

let valid_name name =
  name <> "" && name <> "." && name <> ".." &&
  Filename.is_relative name &&
  not (String.contains name '/') && not (String.contains name '\000')

let read_index index_path =
  let json = with_input index_path (fun ic -> protect_path index_path (fun () -> Yojson.Safe.from_channel ic)) in
  let fields = object_fields index_path json in
  ignore (string_field index_path "original_name" fields);
  let total = nonnegative_int index_path "total_bytes" fields in
  let entries = match member index_path "parts" fields with
    | `List entries -> entries
    | _ -> fail index_path "expected array: parts"
  in
  let parts = List.map (fun entry ->
    let fields = object_fields index_path entry in
    let name = string_field index_path "name" fields in
    if not (valid_name name) then fail index_path ("invalid part name: " ^ name);
    let size = nonnegative_int index_path "size_bytes" fields in
    { name; size }) entries in
  let sum = List.fold_left (fun sum part -> add_checked index_path sum part.size) 0L parts in
  if sum <> total then fail index_path "part sizes do not sum to total_bytes";
  (total, parts)

let join ~index_path ~output_path =
  let total_bytes, parts = read_index index_path in
  let directory = Filename.dirname index_path in
  let part_path p = Filename.concat directory p.name in
  List.iter (fun p ->
    let path = part_path p in
    let st = protect_path path (fun () -> Unix.LargeFile.stat path) in
    if st.Unix.LargeFile.st_kind <> Unix.S_REG then fail path "part is not a regular file";
    if st.Unix.LargeFile.st_size <> p.size then fail path "part size does not match index";
    with_input path (fun _ -> ())) parts;
  with_new_output output_path (fun oc ->
    let buffer = Bytes.create buffer_size in
    List.iter (fun p ->
      let path = part_path p in
      with_input path (fun ic ->
        let rec copy remaining =
          if remaining > 0L then begin
            let wanted = Int64.to_int (Int64.min remaining (Int64.of_int buffer_size)) in
            let n = protect_path path (fun () -> input ic buffer 0 wanted) in
            if n = 0 then fail path "part became shorter during join";
            protect_path output_path (fun () -> output oc buffer 0 n);
            copy (Int64.sub remaining (Int64.of_int n))
          end
        in
        copy p.size;
        if protect_path path (fun () -> input ic buffer 0 1) <> 0 then
          fail path "part became longer during join")) parts);
  { part_count = List.length parts; total_bytes }
