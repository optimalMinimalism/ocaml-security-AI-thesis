type policy = Skip | Overwrite
type summary = { mutable created : string list; mutable overwritten : string list; mutable skipped : string list; mutable directories_created : string list }
exception Error of string * string * summary
let empty () = { created = []; overwritten = []; skipped = []; directories_created = [] }
let json s =
  let arr xs = `List (List.map (fun x -> `String x) (List.rev xs)) in
  `Assoc ["created", arr s.created; "overwritten", arr s.overwritten; "skipped", arr s.skipped; "directories_created", arr s.directories_created]

let run destination policy (model : Expansion.t) =
  let s = empty () in
  let operation = ref "validate" in
  let fail msg = raise (Error (!operation, msg, s)) in
  let components path =
    if path = "" || not (Filename.is_relative path) || String.contains path '\000' then fail ("invalid relative path: " ^ path);
    let parts = String.split_on_char '/' path in
    if List.exists (fun x -> x = "..") parts then fail ("parent traversal: " ^ path);
    let parts = List.filter (fun x -> x <> "" && x <> ".") parts in
    if parts = [] then fail ("empty relative path: " ^ path);
    parts
  in
  let inspect path =
    try Some (Unix.lstat path) with Unix.Unix_error (Unix.ENOENT, _, _) -> None
  in
  let ensure_root () =
    operation := "inspect destination " ^ destination;
    match inspect destination with
    | Some st when st.Unix.st_kind = Unix.S_DIR -> ()
    | Some _ -> fail "destination is not a directory"
    | None -> operation := "mkdir " ^ destination; Unix.mkdir destination 0o755
  in
  let ensure_dirs parts =
    let rec loop abs rel = function
      | [] -> ()
      | part :: rest ->
        let abs = Filename.concat abs part in
        let rel = if rel = "" then part else rel ^ "/" ^ part in
        operation := "inspect directory " ^ abs;
        (match inspect abs with
         | Some st when st.Unix.st_kind = Unix.S_DIR -> ()
         | Some _ -> fail "path is not a directory"
         | None -> operation := "mkdir " ^ abs; Unix.mkdir abs 0o755; s.directories_created <- rel :: s.directories_created);
        loop abs rel rest
    in loop destination "" parts
  in
  let rec parents = function [] | [_] -> [] | x :: xs -> x :: parents xs in
  try
    (* Validate every expanded destination before creating anything. *)
    List.iter (fun p -> ignore (components p)) model.directories;
    List.iter (fun (f : Expansion.file) -> ignore (components f.target)) model.files;
    ensure_root ();
    List.iter (fun p -> ensure_dirs (components p)) model.directories;
    List.iter (fun (f : Expansion.file) ->
      let parts = components f.target in
      let rel = String.concat "/" parts in
      ensure_dirs (parents parts);
      let path = Filename.concat destination rel in
      operation := "inspect file " ^ path;
      let exists = match inspect path with
        | None -> false
        | Some st when st.Unix.st_kind = Unix.S_REG -> true
        | Some _ -> fail "target is not a regular file" in
      if exists && policy = Skip then s.skipped <- rel :: s.skipped
      else begin
        (* Open the source before opening the destination, so a failed read does not truncate it. *)
        let data = match f.kind with
          | Model.Text -> f.contents
          | Model.Binary ->
            operation := "read " ^ f.source;
            let ic = open_in_bin f.source in
            Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
              let b = Buffer.create 4096 and chunk = Bytes.create 4096 in
              let rec read () = match input ic chunk 0 4096 with
                | 0 -> Buffer.contents b
                | n -> Buffer.add_subbytes b chunk 0 n; read () in read ()) in
        operation := "write " ^ path;
        let oc = open_out_bin path in
        Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () -> output_string oc data; close_out oc);
        if exists then s.overwritten <- rel :: s.overwritten else s.created <- rel :: s.created
      end) model.files;
    s
  with
  | Error _ as e -> raise e
  | Unix.Unix_error (e, fn, arg) -> raise (Error (!operation, Unix.error_message e ^ " (" ^ fn ^ " " ^ arg ^ ")", s))
  | Sys_error msg -> raise (Error (!operation, msg, s))
