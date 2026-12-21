type status = Usable | Modified

type error =
  | Io_error of string
  | Invalid_index of string
  | File_modified
  | Invalid_first_line
  | Invalid_count

type t = {
  text_path : string;
  size : int64;
  mtime : float;
  offsets : int64 array;
}

let string_of_error = function
  | Io_error s -> "I/O error: " ^ s
  | Invalid_index s -> "Invalid index: " ^ s
  | File_modified -> "The source file has been modified"
  | Invalid_first_line -> "The first line must be at least 1"
  | Invalid_count -> "The line count must not be negative"

let protect f =
  try f () with
  | Sys_error s -> Error (Io_error s)
  | Unix.Unix_error (code, fn, arg) ->
      Error (Io_error (Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message code)))
  | End_of_file -> Error (Io_error "Unexpected end of file")

let metadata path =
  let stat = Unix.LargeFile.stat path in
  (stat.Unix.LargeFile.st_size, stat.Unix.LargeFile.st_mtime)

let current index =
  let size, mtime = metadata index.text_path in
  size = index.size && mtime = index.mtime

let json_of_index index =
  `Assoc [
    ("version", `Int 1);
    ("size", `String (Int64.to_string index.size));
    ("mtime", `Float index.mtime);
    ("offsets", `List (Array.to_list (Array.map (fun x -> `String (Int64.to_string x)) index.offsets)))
  ]

let build ~text_path ~index_path =
  protect (fun () ->
    let initial_size, initial_mtime = metadata text_path in
    (* Refuse an index path that already refers to the source file. *)
    let same_file =
      try
        let a = Unix.LargeFile.stat text_path in
        let b = Unix.LargeFile.stat index_path in
        a.Unix.LargeFile.st_dev = b.Unix.LargeFile.st_dev &&
        a.Unix.LargeFile.st_ino = b.Unix.LargeFile.st_ino
      with Unix.Unix_error (Unix.ENOENT, _, _) -> false
    in
    if same_file then Error (Io_error "Index and source refer to the same file")
    else
      let ic = open_in_bin text_path in
      let offsets, scanned =
        Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
          let buffer = Bytes.create 65536 in
          let position = ref 0L in
          let at_line_start = ref true in
          let offsets = ref [] in
          let rec scan () =
            let n = input ic buffer 0 (Bytes.length buffer) in
            if n <> 0 then begin
              for i = 0 to n - 1 do
                if !at_line_start then begin
                  offsets := !position :: !offsets;
                  at_line_start := false
                end;
                if Bytes.get buffer i = '\n' then at_line_start := true;
                position := Int64.succ !position
              done;
              scan ()
            end
          in
          scan ();
          (Array.of_list (List.rev !offsets), !position))
      in
      let final_size, final_mtime = metadata text_path in
      if initial_size <> final_size || initial_mtime <> final_mtime || scanned <> initial_size then
        Error File_modified
      else begin
        let index = { text_path; size = initial_size; mtime = initial_mtime; offsets } in
        let oc = open_out_bin index_path in
        Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () ->
          Yojson.Basic.to_channel oc (json_of_index index);
          output_char oc '\n';
          close_out oc);
        Ok (index, Array.length offsets)
      end)

exception Bad_index of string

let parse_index ~text_path json =
  let fail message = raise (Bad_index message) in
  let fields = match json with `Assoc fields -> fields | _ -> fail "Expected an object" in
  let field name =
    match List.filter (fun (key, _) -> key = name) fields with
    | [(_, value)] -> value
    | [] -> fail ("Missing field: " ^ name)
    | _ -> fail ("Duplicate field: " ^ name)
  in
  (match field "version" with `Int 1 -> () | _ -> fail "Unsupported version");
  let int64_field name =
    match field name with
    | `String s -> (try Int64.of_string s with Failure _ -> fail ("Invalid " ^ name))
    | _ -> fail ("Invalid " ^ name)
  in
  let size = int64_field "size" in
  if size < 0L then fail "Negative size";
  let mtime = match field "mtime" with
    | `Float f -> f
    | `Int i -> float_of_int i
    | _ -> fail "Invalid mtime"
  in
  if not (Float.is_finite mtime) then fail "Invalid mtime";
  let offsets = match field "offsets" with
    | `List values -> Array.of_list (List.map (function
        | `String s -> (try Int64.of_string s with Failure _ -> fail "Invalid offset")
        | _ -> fail "Invalid offset") values)
    | _ -> fail "Invalid offsets"
  in
  if size = 0L && Array.length offsets <> 0 then fail "Offsets for an empty file";
  if size > 0L && (Array.length offsets = 0 || offsets.(0) <> 0L) then fail "Missing first offset";
  Array.iteri (fun i offset ->
    if offset < 0L || offset >= size || (i > 0 && offset <= offsets.(i - 1)) then
      fail "Offsets are out of range or not strictly increasing") offsets;
  { text_path; size; mtime; offsets }

let open_index ~text_path ~index_path =
  protect (fun () ->
    try
      let json = Yojson.Basic.from_file index_path in
      let index = parse_index ~text_path json in
      let status = if current index then Usable else Modified in
      Ok (index, status, Array.length index.offsets)
    with
    | Yojson.Json_error s -> Error (Invalid_index s)
    | Bad_index s -> Error (Invalid_index s))

let read_lines index ~first ~count =
  if first < 1 then Error Invalid_first_line
  else if count < 0 then Error Invalid_count
  else protect (fun () ->
    if not (current index) then Error File_modified
    else if count = 0 || first > Array.length index.offsets then Ok []
    else
      let ic = open_in_bin index.text_path in
      Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
        LargeFile.seek_in ic index.offsets.(first - 1);
        let available = Array.length index.offsets - (first - 1) in
        let wanted = min count available in
        let rec collect n acc =
          if n = wanted then List.rev acc
          else
            let line = input_line ic in
            collect (n + 1) ((first + n, line) :: acc)
        in
        let lines = collect 0 [] in
        if current index then Ok lines else Error File_modified))
