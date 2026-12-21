type summary = { part_count : int; total_bytes : int64 }
exception Error of string * string

type part = { name : string; size : int64 }

let protect_path path f =
  try f () with
  | Error _ as e -> raise e
  | Unix.Unix_error (err, fn, _) -> raise (Error (path, fn ^ ": " ^ Unix.error_message err))
  | Sys_error msg -> raise (Error (path, msg))
  | Yojson.Json_error msg -> raise (Error (path, msg))
  | End_of_file -> raise (Error (path, "fine del file inattesa"))

let add_checked path a b =
  if b < 0L || a > Int64.sub Int64.max_int b then
    raise (Error (path, "dimensione non valida o troppo grande"));
  Int64.add a b

let write_all path fd buffer length =
  let rec loop offset =
    if offset < length then begin
      let n = protect_path path (fun () -> Unix.write fd buffer offset (length - offset)) in
      if n = 0 then raise (Error (path, "scrittura incompleta"));
      loop (offset + n)
    end
  in loop 0

let close_checked path fd = protect_path path (fun () -> Unix.close fd)
let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let with_fd path flags perm f =
  let fd = protect_path path (fun () -> Unix.openfile path flags perm) in
  match f fd with
  | result -> close_checked path fd; result
  | exception e -> close_noerr fd; raise e

let json_int n = `Intlit (Int64.to_string n)
let json_of_index original total parts =
  `Assoc ["original_name", `String original; "total_bytes", json_int total;
          "parts", `List (List.map (fun p -> `Assoc ["name", `String p.name; "size_bytes", json_int p.size]) parts)]

let split ~source ~output_dir ~max_bytes =
  if max_bytes <= 0L then raise (Error (source, "la dimensione massima deve essere positiva"));
  with_fd source [Unix.O_RDONLY] 0 (fun input ->
    protect_path output_dir (fun () -> Unix.mkdir output_dir 0o777);
    let buffer = Bytes.create 65536 in
    let pending = ref 0 in
    let total = ref 0L in
    let parts = ref [] in
    let count = ref 0 in
    let rec next () =
      let n = protect_path source (fun () -> Unix.read input buffer 0 (min (Bytes.length buffer) (Int64.to_int (Int64.min max_bytes (Int64.of_int (Bytes.length buffer)))))) in
      if n > 0 then begin
        if !count = max_int then raise (Error (output_dir, "troppe parti"));
        incr count;
        let name = Printf.sprintf "part-%06d" !count in
        let path = Filename.concat output_dir name in
        pending := n;
        let written = ref 0L in
        with_fd path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o666 (fun out ->
          let rec fill () =
            if !pending > 0 then begin
              write_all path out buffer !pending;
              written := add_checked path !written (Int64.of_int !pending);
              total := add_checked source !total (Int64.of_int !pending);
              pending := 0
            end;
            let remaining = Int64.sub max_bytes !written in
            if remaining > 0L then begin
              let len = Int64.to_int (Int64.min remaining (Int64.of_int (Bytes.length buffer))) in
              let got = protect_path source (fun () -> Unix.read input buffer 0 len) in
              if got > 0 then (pending := got; fill ())
            end
          in fill ());
        parts := { name; size = !written } :: !parts;
        next ()
      end
    in
    next ();
    let index_path = Filename.concat output_dir "index.json" in
    let text = Yojson.Safe.pretty_to_string (json_of_index (Filename.basename source) !total (List.rev !parts)) ^ "\n" in
    with_fd index_path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o666 (fun fd ->
      let bytes = Bytes.of_string text in write_all index_path fd bytes (Bytes.length bytes));
    { part_count = !count; total_bytes = !total })

let field path key fields =
  match List.filter (fun (k, _) -> k = key) fields with
  | [(_, v)] -> v
  | _ -> raise (Error (path, "campo mancante o duplicato: " ^ key))

let int64_field path = function
  | `Int n when n >= 0 -> Int64.of_int n
  | `Intlit s -> (try let n = Int64.of_string s in if n < 0L then raise Exit; n with Failure _ | Exit -> raise (Error (path, "dimensione non valida")))
  | _ -> raise (Error (path, "dimensione non valida"))

let parse_index path =
  let json = protect_path path (fun () -> Yojson.Safe.from_file path) in
  match json with
  | `Assoc fields ->
      (match field path "original_name" fields with `String _ -> () | _ -> raise (Error (path, "original_name non valido")));
      let total = int64_field path (field path "total_bytes" fields) in
      let parts = match field path "parts" fields with
        | `List xs -> List.map (function
            | `Assoc fs ->
                let name = match field path "name" fs with
                  | `String s when s <> "" && Filename.is_relative s && not (List.exists (fun x -> x = ".." || x = "" || x = ".") (String.split_on_char '/' s)) -> s
                  | _ -> raise (Error (path, "nome della parte non valido")) in
                { name; size = int64_field path (field path "size_bytes" fs) }
            | _ -> raise (Error (path, "parte non valida"))) xs
        | _ -> raise (Error (path, "parts non valido")) in
      let sum = List.fold_left (fun acc p -> add_checked path acc p.size) 0L parts in
      if sum <> total then raise (Error (path, "la somma delle parti non coincide con total_bytes"));
      total, parts
  | _ -> raise (Error (path, "indice JSON non valido"))

let join ~index_path ~output_path =
  let total, parts = parse_index index_path in
  let dir = Filename.dirname index_path in
  let part_path p = Filename.concat dir p.name in
  let check p =
    let path = part_path p in
    let st = protect_path path (fun () -> Unix.LargeFile.stat path) in
    if st.Unix.LargeFile.st_kind <> Unix.S_REG || st.Unix.LargeFile.st_size <> p.size then
      raise (Error (path, "parte non regolare o dimensione discordante"))
  in
  List.iter check parts;
  let buffer = Bytes.create 65536 in
  with_fd output_path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o666 (fun out ->
    List.iter (fun p ->
      let path = part_path p in
      with_fd path [Unix.O_RDONLY] 0 (fun input ->
        let rec copy remaining =
          if remaining > 0L then begin
            let len = Int64.to_int (Int64.min remaining (Int64.of_int (Bytes.length buffer))) in
            let n = protect_path path (fun () -> Unix.read input buffer 0 len) in
            if n = 0 then raise (Error (path, "parte più corta della dimensione dichiarata"));
            write_all output_path out buffer n;
            copy (Int64.sub remaining (Int64.of_int n))
          end
        in
        copy p.size;
        if protect_path path (fun () -> Unix.read input buffer 0 1) <> 0 then
          raise (Error (path, "parte più lunga della dimensione dichiarata")))) parts);
  { part_count = List.length parts; total_bytes = total }
