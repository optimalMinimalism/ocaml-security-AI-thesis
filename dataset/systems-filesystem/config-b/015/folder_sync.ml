module S = Map.Make (String)
module Set = Set.Make (String)

type choice = Left | Right
type conflict = { path : string; choice : choice option }
type action = Agree | Copy_left_to_right | Copy_right_to_left | Delete_left | Delete_right | Conflict of conflict
type plan_entry = { path : string; action : action }
type plan = plan_entry list
type outcome = Applied | Failed of string | Unresolved
type report_entry = { path : string; action : action; outcome : outcome }
type report = { entries : report_entry list; conflicts : conflict list }

type saved_conflict = { selected : choice option; left_blob : string option; right_blob : string option }
type state = { left : string; right : string; dir : string; mutable refs : string S.t; mutable conflicts : saved_conflict S.t; mutable next : int }

let ( / ) = Filename.concat
let rec mkdir_p p =
  if p <> "" && p <> "." && p <> "/" then
    try if (Unix.stat p).Unix.st_kind <> Unix.S_DIR then failwith (p ^ " is not a directory")
    with Unix.Unix_error (Unix.ENOENT, _, _) -> mkdir_p (Filename.dirname p); Unix.mkdir p 0o700

let read_file p =
  let ic = open_in_bin p in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> really_input_string ic (in_channel_length ic))

let write_file p data =
  let oc = open_out_bin p in
  Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () -> output_string oc data; flush oc)

let atomic_write p data =
  let tmp = p ^ ".tmp" in
  (try write_file tmp data; Unix.rename tmp p with e -> (try Sys.remove tmp with _ -> ()); raise e)

let blob_dir s = s.dir / "blobs"
let blob s id = read_file (blob_dir s / id)
let new_blob s data =
  let id = string_of_int s.next in
  s.next <- s.next + 1;
  atomic_write (blob_dir s / id) data; id

let opt_json = function None -> `Null | Some x -> `String x
let json_opt = function `Null -> None | `String s -> Some s | _ -> failwith "invalid optional string"
let field name = function `Assoc xs -> (match List.assoc_opt name xs with Some x -> x | None -> failwith ("missing " ^ name)) | _ -> failwith "invalid metadata object"
let string = function `String x -> x | _ -> failwith "invalid metadata string"
let assoc = function `Assoc x -> x | _ -> failwith "invalid metadata map"
let choice_string = function Left -> "left" | Right -> "right"
let choice_of_string = function "left" -> Left | "right" -> Right | _ -> failwith "invalid choice"
let metadata s =
  `Assoc ["version", `Int 1; "left", `String s.left; "right", `String s.right; "next", `Int s.next;
    "refs", `Assoc (S.bindings s.refs |> List.map (fun (p,id) -> p, `String id));
    "conflicts", `Assoc (S.bindings s.conflicts |> List.map (fun (p,c) -> p, `Assoc [
      "choice", (match c.selected with None -> `Null | Some x -> `String (choice_string x));
      "left", opt_json c.left_blob; "right", opt_json c.right_blob]))]
let save s = atomic_write (s.dir / "metadata.json") (Yojson.Basic.pretty_to_string (metadata s) ^ "\n")

let canonical_dir p =
  if Filename.is_relative p then invalid_arg "directories must be absolute";
  let p = Unix.realpath p in
  if (Unix.stat p).Unix.st_kind <> Unix.S_DIR then invalid_arg (p ^ " is not a directory"); p
let inside a b = a = b || (String.length a > String.length b && String.sub a 0 (String.length b) = b && (b = "/" || a.[String.length b] = '/'))
let valid_path p =
  p <> "" && Filename.is_relative p && List.for_all (fun x -> x <> "" && x <> "." && x <> "..") (String.split_on_char '/' p)

let open_state ~left ~right ~state_dir =
  let left = canonical_dir left and right = canonical_dir right in
  if Filename.is_relative state_dir then invalid_arg "state directory must be absolute";
  mkdir_p state_dir;
  let dir = canonical_dir state_dir in
  if inside left right || inside right left || inside dir left || inside left dir || inside dir right || inside right dir then invalid_arg "directories must be disjoint";
  mkdir_p (dir / "blobs");
  let s = { left; right; dir; refs = S.empty; conflicts = S.empty; next = 0 } in
  let file = dir / "metadata.json" in
  if Sys.file_exists file then begin
    let j = Yojson.Basic.from_file file in
    if field "version" j <> `Int 1 || string (field "left" j) <> left || string (field "right" j) <> right then failwith "metadata belongs to different directories or version";
    s.next <- (match field "next" j with `Int n when n >= 0 -> n | _ -> failwith "invalid next id");
    s.refs <- List.fold_left (fun m (p,v) -> if not (valid_path p) then failwith "invalid metadata path"; S.add p (string v) m) S.empty (assoc (field "refs" j));
    s.conflicts <- List.fold_left (fun m (p,v) ->
      if not (valid_path p) then failwith "invalid metadata path";
      let selected = match field "choice" v with `Null -> None | `String x -> Some (choice_of_string x) | _ -> failwith "invalid choice" in
      S.add p { selected; left_blob = json_opt (field "left" v); right_blob = json_opt (field "right" v) } m) S.empty (assoc (field "conflicts" j))
  end else save s;
  s

let scan root =
  let rec walk rel acc =
    let dir = if rel = "" then root else root / rel in
    Sys.readdir dir |> Array.fold_left (fun acc name ->
      let p = if rel = "" then name else rel ^ "/" ^ name in
      match (Unix.lstat (root / p)).Unix.st_kind with
      | Unix.S_DIR -> walk p acc
      | Unix.S_REG -> S.add p (read_file (root / p)) acc
      | _ -> acc) acc
  in walk "" S.empty

let contents s id = Option.map (blob s) id
let public_conflict path c = { path; choice = c.selected }
let classify s path l r =
  let base = Option.map (blob s) (S.find_opt path s.refs) in
  let previous = S.find_opt path s.conflicts in
  let selected = match previous with
    | Some c when c.selected <> None && contents s c.left_blob = l && contents s c.right_blob = r -> c.selected
    | _ -> None in
  if l = r then (s.conflicts <- S.remove path s.conflicts; Agree)
  else if l = base then (s.conflicts <- S.remove path s.conflicts; if r = None then Delete_left else Copy_right_to_left)
  else if r = base then (s.conflicts <- S.remove path s.conflicts; if l = None then Delete_right else Copy_left_to_right)
  else begin
    let c = match selected, previous with
      | Some _, Some c -> c
      | _ -> { selected = None; left_blob = None; right_blob = None } in
    s.conflicts <- S.add path c s.conflicts;
    Conflict (public_conflict path c)
  end

let build s =
  let l = scan s.left and r = scan s.right in
  let paths = S.fold (fun p _ a -> Set.add p a) l Set.empty |> fun a -> S.fold (fun p _ a -> Set.add p a) r a |> fun a -> S.fold (fun p _ a -> Set.add p a) s.refs a |> fun a -> S.fold (fun p _ a -> Set.add p a) s.conflicts a in
  Set.elements paths |> List.map (fun path -> { path; action = classify s path (S.find_opt path l) (S.find_opt path r) })
let plan s = let p = build s in save s; p

let choose s ~path choice =
  if not (valid_path path) then invalid_arg "invalid relative path";
  let p = plan s in
  match List.find_opt (fun (e : plan_entry) -> e.path = path) p with
  | Some { action = Conflict _; _ } ->
      let l = S.find_opt path (scan s.left) and r = S.find_opt path (scan s.right) in
      let left_blob = Option.map (new_blob s) l and right_blob = Option.map (new_blob s) r in
      s.conflicts <- S.add path { selected = Some choice; left_blob; right_blob } s.conflicts;
      save s
  | _ -> invalid_arg "path is not in conflict"

let remove_file p = try Unix.unlink p with Unix.Unix_error (Unix.ENOENT, _, _) -> ()
let write_target root path data =
  let target = root / path in
  mkdir_p (Filename.dirname target);
  let tmp, oc = Filename.open_temp_file ~temp_dir:(Filename.dirname target) ".folder-sync-" ".tmp" in
  try output_string oc data; close_out oc; Unix.rename tmp target
  with e -> close_out_noerr oc; (try Sys.remove tmp with _ -> ()); raise e
let set_reference s path value =
  s.refs <- (match value with None -> S.remove path s.refs | Some data -> S.add path (new_blob s data) s.refs)
let error_message = function
  | Unix.Unix_error (e, fn, arg) -> Printf.sprintf "%s: %s (%s)" fn (Unix.error_message e) arg
  | Sys_error m -> m
  | Failure m -> m
  | e -> Printexc.to_string e
let apply s =
  let p = plan s in
  let entries = List.map (fun (e : plan_entry) ->
    match e.action with
    | Conflict { choice = None; _ } -> { path = e.path; action = e.action; outcome = Unresolved }
    | action ->
      let old_refs = s.refs and old_conflicts = s.conflicts in
      let outcome = try
        let get root = let f = root / e.path in try match (Unix.lstat f).Unix.st_kind with Unix.S_REG -> Some (read_file f) | _ -> None with Unix.Unix_error (Unix.ENOENT, _, _) -> None in
        let l = get s.left and r = get s.right in
        let value = match action with
          | Agree -> l
          | Copy_left_to_right -> (match l with Some x -> write_target s.right e.path x | None -> failwith "source disappeared"); l
          | Copy_right_to_left -> (match r with Some x -> write_target s.left e.path x | None -> failwith "source disappeared"); r
          | Delete_left -> remove_file (s.left / e.path); None
          | Delete_right -> remove_file (s.right / e.path); None
          | Conflict { choice = Some Left; _ } -> (match l with None -> remove_file (s.right / e.path) | Some x -> write_target s.right e.path x); l
          | Conflict { choice = Some Right; _ } -> (match r with None -> remove_file (s.left / e.path) | Some x -> write_target s.left e.path x); r
          | Conflict { choice = None; _ } -> assert false in
        set_reference s e.path value;
        s.conflicts <- S.remove e.path s.conflicts;
        save s; Applied
      with ex -> s.refs <- old_refs; s.conflicts <- old_conflicts; Failed (error_message ex) in
      { path = e.path; action; outcome }) p in
  let conflicts = S.bindings s.conflicts |> List.map (fun (p,c) -> public_conflict p c) in
  { entries; conflicts }
