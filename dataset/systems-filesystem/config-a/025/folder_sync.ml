module M = Map.Make (String)
module S = Set.Make (String)

type side = Left | Right
type choice = { selected : side }
type conflict = {
  path : string;
  left_present : bool;
  right_present : bool;
  choice : choice option;
}
type action = Agree | Copy of side | Delete of side | Conflict | Unreadable of string
type plan_item = { path : string; action : action }
type plan = { items : plan_item list; conflicts : conflict list }
type outcome = Applied | Already_agreed | Blocked | Failed of string
type report_item = {
  path : string;
  action : action;
  outcome : outcome;
  conflict : conflict option;
}
type report = { results : report_item list; remaining : conflict list }

type snapshot = string option
type pending = { l : snapshot; r : snapshot; selected : side option }
type entry = { base : snapshot; pending : pending option }
type t = {
  left : string;
  right : string;
  state_dir : string;
  mutable entries : entry M.t;
}

let empty = { base = None; pending = None }
let other = function Left -> Right | Right -> Left
let side_name = function Left -> "left" | Right -> "right"
let side_of_string = function
  | "left" -> Left | "right" -> Right
  | _ -> failwith "Invalid side in metadata"

let valid_path p =
  p <> "" && Filename.is_relative p
  && List.for_all (fun s -> s <> "" && s <> "." && s <> "..")
       (String.split_on_char '/' p)

let require_path p =
  if not (valid_path p) then invalid_arg "Invalid relative path"

let stat_opt p =
  try Some (Unix.lstat p) with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> None

let rec mkdirs p =
  match stat_opt p with
  | Some st when st.Unix.st_kind = Unix.S_DIR -> ()
  | Some _ -> failwith ("Not a directory (or symbolic link): " ^ p)
  | None ->
      let parent = Filename.dirname p in
      if parent = p then failwith ("Cannot create directory: " ^ p);
      mkdirs parent;
      Unix.mkdir p 0o700

let read_binary p =
  let ic = open_in_bin p in
  Fun.protect ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let write_channel oc text =
  Fun.protect ~finally:(fun () -> close_out_noerr oc)
    (fun () -> output_string oc text; flush oc)

let atomic_write path text =
  let tmp, oc = Filename.open_temp_file ~mode:[Open_binary]
      ~temp_dir:(Filename.dirname path) ".sync-" ".tmp" in
  Fun.protect
    ~finally:(fun () -> try Unix.unlink tmp with Unix.Unix_error _ -> ())
    (fun () -> write_channel oc text; Unix.rename tmp path)

(* lstat each component: a symlink is never traversed, even as a parent. *)
let snapshot root rel =
  require_path rel;
  let rec walk dir = function
    | [] -> None
    | name :: rest ->
        let p = Filename.concat dir name in
        match stat_opt p with
        | None -> None
        | Some st ->
            match st.Unix.st_kind, rest with
            | Unix.S_REG, [] -> Some (read_binary p)
            | Unix.S_DIR, _ :: _ -> walk p rest
            | _ -> None
  in
  walk root (String.split_on_char '/' rel)

let root t = function Left -> t.left | Right -> t.right

let conflict_of path (p : pending) : conflict =
  { path; left_present = Option.is_some p.l;
    right_present = Option.is_some p.r;
    choice = Option.map (fun selected -> { selected }) p.selected }

let conflicts t =
  M.bindings t.entries
  |> List.filter_map (fun (path, e) ->
         Option.map (conflict_of path) e.pending)

let field name = function
  | `Assoc xs -> (try List.assoc name xs with Not_found -> failwith ("Missing " ^ name))
  | _ -> failwith "Expected JSON object"
let string = function `String s -> s | _ -> failwith "Expected JSON string"
let list = function `List xs -> xs | _ -> failwith "Expected JSON array"

(* Content is deliberately compared as complete binary strings, never hashes.
   Fresh immutable blobs are written before the atomic metadata replacement.
   Old blobs are retained: an interrupted save cannot invalidate old metadata. *)
let save t =
  let blob_dir = Filename.concat t.state_dir "blobs" in
  mkdirs blob_dir;
  let blob = function
    | None -> `Null
    | Some bytes ->
        let p, oc = Filename.open_temp_file ~mode:[Open_binary]
            ~temp_dir:blob_dir "content-" ".bin" in
        write_channel oc bytes;
        `String (Filename.basename p)
  in
  let records = M.bindings t.entries |> List.map (fun (path, e) ->
      let pending = match e.pending with
        | None -> `Null
        | Some p -> `Assoc [
            "left", blob p.l; "right", blob p.r;
            "choice", (match p.selected with
              | None -> `Null | Some s -> `String (side_name s))]
      in
      `Assoc ["path", `String path; "base", blob e.base;
              "conflict", pending]) in
  let json = `Assoc ["version", `Int 1; "left", `String t.left;
                     "right", `String t.right; "entries", `List records] in
  atomic_write (Filename.concat t.state_dir "metadata.json")
    (Yojson.Basic.pretty_to_string json ^ "\n")

let contains parent child =
  parent = child ||
  let prefix = if parent = "/" then "/" else parent ^ "/" in
  String.starts_with ~prefix child

let disjoint a b = not (contains a b || contains b a)

let canonical_directory p =
  if Filename.is_relative p then invalid_arg "Absolute directory required";
  let p = Unix.realpath p in
  if (Unix.stat p).Unix.st_kind <> Unix.S_DIR then
    invalid_arg "Directory required";
  p

let open_state ~left ~right ~state_dir =
  let left = canonical_directory left and right = canonical_directory right in
  if not (disjoint left right) then invalid_arg "Collection roots overlap";
  if Filename.is_relative state_dir then invalid_arg "Absolute state directory required";
  (* Resolve the existing ancestor before creating anything in the state path. *)
  let rec resolve p =
    match stat_opt p with
    | Some _ -> Unix.realpath p
    | None ->
        let parent = Filename.dirname p in
        if p = parent then failwith "Cannot resolve state directory";
        Filename.concat (resolve parent) (Filename.basename p)
  in
  let state_dir = resolve state_dir in
  if not (disjoint left state_dir && disjoint right state_dir) then
    invalid_arg "State directory overlaps a collection";
  mkdirs state_dir;
  let state_dir = canonical_directory state_dir in
  let t = { left; right; state_dir; entries = M.empty } in
  let meta = Filename.concat state_dir "metadata.json" in
  (match stat_opt meta with
   | None -> save t
   | Some st ->
       if st.Unix.st_kind <> Unix.S_REG then failwith "Invalid metadata file";
       let json = Yojson.Basic.from_file meta in
       if field "version" json <> `Int 1 then failwith "Unsupported metadata version";
       if string (field "left" json) <> left || string (field "right" json) <> right then
         failwith "State belongs to different collection roots";
       let blob = function
         | `Null -> None
         | value ->
             let name = string value in
             if name = "" || name = "." || name = ".."
                || Filename.basename name <> name then failwith "Invalid blob name";
             let p = Filename.concat (Filename.concat state_dir "blobs") name in
             (match stat_opt p with
              | Some st when st.Unix.st_kind = Unix.S_REG -> Some (read_binary p)
              | _ -> failwith "Missing or invalid content blob")
       in
       t.entries <- List.fold_left (fun acc value ->
           let path = string (field "path" value) in
           require_path path;
           if M.mem path acc then failwith "Duplicate metadata path";
           let base = blob (field "base" value) in
           let pending = match field "conflict" value with
             | `Null -> None
             | p -> Some { l = blob (field "left" p); r = blob (field "right" p);
                           selected = (match field "choice" p with
                             | `Null -> None
                             | v -> Some (side_of_string (string v))) }
           in
           M.add path { base; pending } acc)
         M.empty (list (field "entries" json)));
  t

(* Enumeration errors are retained as path errors. A failed directory scan
   also blocks all known descendants so they cannot be mistaken for deletions. *)
let scan root =
  let paths = ref S.empty and errors = ref M.empty in
  let rec visit rel =
    let full = if rel = "" then root else Filename.concat root rel in
    try
      let names = Sys.readdir full in
      Array.iter (fun name ->
          let p = if rel = "" then name else rel ^ "/" ^ name in
          try
            match (Unix.lstat (Filename.concat root p)).Unix.st_kind with
            | Unix.S_REG -> paths := S.add p !paths
            | Unix.S_DIR -> visit p
            | _ -> ()
          with exn -> errors := M.add p (Printexc.to_string exn) !errors)
        names
    with exn -> errors := M.add rel (Printexc.to_string exn) !errors
  in
  visit "";
  !paths, !errors

let scan_error errors path =
  M.bindings errors |> List.find_opt (fun (prefix, _) ->
      prefix = "" || prefix = path || String.starts_with ~prefix:(prefix ^ "/") path)
  |> Option.map snd

let propagation source value =
  match value with Some _ -> Copy source | None -> Delete (other source)

let plan t =
  let lp, le = scan t.left and rp, re = scan t.right in
  let paths = M.fold (fun path _ acc -> S.add path acc) t.entries (S.union lp rp) in
  let paths = M.fold (fun path _ acc -> S.add path acc) le paths in
  let paths = M.fold (fun path _ acc -> S.add path acc) re paths in
  let items = S.elements paths |> List.map (fun path ->
      let action =
        try
          (match scan_error le path, scan_error re path with
           | Some e, _ | _, Some e -> failwith e
           | _ -> ());
          let l = snapshot t.left path and r = snapshot t.right path in
          let e = Option.value ~default:empty (M.find_opt path t.entries) in
          let retained = match e.pending with
            | Some p when p.l = l && p.r = r -> p.selected
            | _ -> None
          in
          let action, pending =
            if l = r then Agree, None
            else if l = e.base then propagation Right r, None
            else if r = e.base then propagation Left l, None
            else
              let p = { l; r; selected = retained } in
              let action = match retained with
                | None -> Conflict
                | Some Left -> propagation Left l
                | Some Right -> propagation Right r
              in
              action, Some p
          in
          t.entries <- M.add path { e with pending } t.entries;
          action
        with exn -> Unreadable (Printexc.to_string exn)
      in
      ({ path; action } : plan_item)) in
  save t;
  { items; conflicts = conflicts t }

let choose t ~path selected =
  require_path path;
  let p = plan t in
  (match List.find_opt (fun (i : plan_item) -> i.path = path) p.items with
   | Some { action = Unreadable message; _ } -> failwith message
   | _ -> ());
  let e = Option.value ~default:empty (M.find_opt path t.entries) in
  match e.pending with
  | None -> invalid_arg ("Not a current conflict: " ^ path)
  | Some pending ->
      (* plan has just captured the current bytes of both sides. *)
      let pending = { pending with selected = Some selected } in
      t.entries <- M.add path { e with pending = Some pending } t.entries;
      save t;
      conflict_of path pending

let ensure_parent root rel =
  let components = String.split_on_char '/' rel in
  let rec walk dir = function
    | [] | [_] -> dir
    | name :: rest ->
        let next = Filename.concat dir name in
        (match stat_opt next with
         | None -> Unix.mkdir next 0o700
         | Some st when st.Unix.st_kind = Unix.S_DIR -> ()
         | Some _ -> failwith ("Unsafe or non-directory parent: " ^ next));
        walk next rest
  in
  ignore (walk root components)

let safe_target root rel =
  ensure_parent root rel;
  let target = Filename.concat root rel in
  (match stat_opt target with
   | None -> ()
   | Some st when st.Unix.st_kind = Unix.S_REG -> ()
   | Some _ -> failwith ("Target is not a regular file: " ^ target));
  target

let apply t =
  let p = plan t in
  let results = List.map (fun (item : plan_item) ->
      let path = item.path in
      let outcome =
        match item.action with
        | Conflict -> Blocked
        | Unreadable message -> Failed message
        | action ->
            try
              (match action with
               | Copy source ->
                   let bytes = match snapshot (root t source) path with
                     | Some b -> b | None -> failwith "Source is absent" in
                   let target = safe_target (root t (other source)) path in
                   atomic_write target bytes
               | Delete target_side ->
                   let target = safe_target (root t target_side) path in
                   (match stat_opt target with None -> () | Some _ -> Unix.unlink target)
               | Agree -> ()
               | Conflict | Unreadable _ -> assert false);
              let l = snapshot t.left path and r = snapshot t.right path in
              if l <> r then failwith "Verification failed: contents differ";
              t.entries <- M.add path { base = l; pending = None } t.entries;
              if action = Agree then Already_agreed else Applied
            with exn -> Failed (Printexc.to_string exn)
      in
      let conflict = match M.find_opt path t.entries with
        | Some { pending = Some pending; _ } -> Some (conflict_of path pending)
        | _ -> None in
      ({ path; action = item.action; outcome; conflict } : report_item)) p.items in
  (* Each failed operation has retained its previous baseline. Refreshing here
     also invalidates choices if a failed operation nevertheless changed bytes. *)
  ignore (plan t);
  { results; remaining = conflicts t }
