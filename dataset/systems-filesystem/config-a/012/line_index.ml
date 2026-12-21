type status = Usable | Modified

type t = {
  text_path : string;
  size : int64;
  mtime : float;
  offsets : int64 array;
}

let metadata path =
  let stat = Unix.LargeFile.stat path in
  (stat.Unix.LargeFile.st_size, stat.Unix.LargeFile.st_mtime)

let status index =
  let size, mtime = metadata index.text_path in
  if size = index.size && mtime = index.mtime then Usable else Modified

let save index path =
  let json =
    `Assoc [
      ("version", `Int 1);
      ("size", `String (Int64.to_string index.size));
      ("mtime", `Float index.mtime);
      ("offsets", `List (Array.to_list (Array.map (fun x -> `String (Int64.to_string x)) index.offsets)))
    ]
  in
  let oc = open_out_bin path in
  Fun.protect ~finally:(fun () -> close_out_noerr oc)
    (fun () -> Yojson.Basic.to_channel oc json; flush oc)

let build ~text_path ~index_path =
  let size, mtime = metadata text_path in
  let ic = open_in_bin text_path in
  let offsets =
    Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
      let buffer = Bytes.create 65536 in
      let position = ref 0L in
      let at_line_start = ref true in
      let starts = ref [] in
      let rec scan () =
        let n = input ic buffer 0 (Bytes.length buffer) in
        if n <> 0 then begin
          for i = 0 to n - 1 do
            if !at_line_start then begin
              starts := !position :: !starts;
              at_line_start := false
            end;
            if Bytes.get buffer i = '\n' then at_line_start := true;
            position := Int64.succ !position
          done;
          scan ()
        end
      in
      scan ();
      if !position <> size || metadata text_path <> (size, mtime) then
        failwith "Text file changed while building index";
      Array.of_list (List.rev !starts))
  in
  let index = { text_path; size; mtime; offsets } in
  save index index_path;
  (index, Array.length offsets)

let open_index ~text_path ~index_path =
  let json = Yojson.Basic.from_file index_path in
  let member name = Yojson.Basic.Util.member name json in
  let invalid () = invalid_arg "Invalid line index" in
  let parse_int64 = function
    | `String s -> (try Int64.of_string s with Failure _ -> invalid ())
    | _ -> invalid ()
  in
  let version = match member "version" with `Int x -> x | _ -> invalid () in
  if version <> 1 then invalid ();
  let size = parse_int64 (member "size") in
  let mtime = match member "mtime" with
    | `Float x -> x
    | `Int x -> float_of_int x
    | _ -> invalid ()
  in
  let offsets = match member "offsets" with
    | `List xs -> Array.of_list (List.map parse_int64 xs)
    | _ -> invalid ()
  in
  if size < 0L || not (Float.is_finite mtime) then invalid ();
  if (size = 0L) <> (Array.length offsets = 0) then invalid ();
  Array.iteri (fun i offset ->
    if offset < 0L || offset >= size ||
       (i = 0 && offset <> 0L) ||
       (i > 0 && offset <= offsets.(i - 1)) then invalid ()) offsets;
  let index = { text_path; size; mtime; offsets } in
  (index, status index, Array.length offsets)

let read_lines index ~first ~count =
  if first < 1 then Error "first must be at least 1"
  else if count < 0 then Error "count must be non-negative"
  else if status index = Modified then Error "text file has changed"
  else if count = 0 || first > Array.length index.offsets then Ok []
  else
    let ic = open_in_bin index.text_path in
    Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
      LargeFile.seek_in ic index.offsets.(first - 1);
      let remaining = min count (Array.length index.offsets - first + 1) in
      let rec read number left acc =
        if left = 0 then List.rev acc
        else
          let line = input_line ic in
          read (number + 1) (left - 1) ((number, line) :: acc)
      in
      let lines = read first remaining [] in
      if status index = Modified then Error "text file has changed" else Ok lines)
