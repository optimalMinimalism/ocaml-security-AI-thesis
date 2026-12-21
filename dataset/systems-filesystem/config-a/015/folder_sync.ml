module M = Map.Make (String)
module S = Set.Make (String)

type choice = Left | Right
type conflict = { path : string; choice : choice option }
type action = Agree | Copy_left_to_right | Copy_right_to_left | Delete_left | Delete_right | Conflict of conflict
type plan_entry = { path : string; action : action }
type report_entry = { path : string; action : action; outcome : string; conflict : conflict option }
type saved = { selected : choice option; left_snapshot : string option; right_snapshot : string option }
type state = { left : string; right : string; dir : string; mutable refs : string M.t; mutable conflicts : saved M.t; mutable serial : int }

let protect_in file f = let ic = open_in_bin file in Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> f ic)
let read_file file = protect_in file (fun ic -> really_input_string ic (in_channel_length ic))
let write_file file data = let oc = open_out_bin file in Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () -> output_string oc data; close_out oc)
let rec mkdir_p p =
  if p <> "" && p <> "/" then
    try if (Unix.stat p).Unix.st_kind <> Unix.S_DIR then failwith (p ^ " is not a directory")
    with Unix.Unix_error (Unix.ENOENT, _, _) -> mkdir_p (Filename.dirname p); Unix.mkdir p 0o700
let normalize_dir p =
  if Filename.is_relative p then invalid_arg "directory must be absolute";
  Unix.realpath p
let inside parent child = child = parent || (String.length child > String.length parent && String.sub child 0 (String.length parent) = parent && (parent = "/" || child.[String.length parent] = '/'))
let json_string = function `String s -> s | _ -> failwith "invalid metadata string"
let json_opt = function `Null -> None | `String s -> Some s | _ -> failwith "invalid metadata optional string"
let json_choice = function `Null -> None | `String "left" -> Some Left | `String "right" -> Some Right | _ -> failwith "invalid metadata choice"
let jopt = function None -> `Null | Some s -> `String s
let choice_json = function None -> `Null | Some Left -> `String "left" | Some Right -> `String "right"
let metadata st = Filename.concat st.dir "metadata.json"
let blob st id = Filename.concat (Filename.concat st.dir "blobs") id
let valid_id s = String.length s > 0 && String.for_all (function '0'..'9' -> true | _ -> false) s
let check_id s = if not (valid_id s) then failwith "invalid blob identifier" else s
let valid_path p = p <> "" && Filename.is_relative p && List.for_all (fun x -> x <> "" && x <> "." && x <> "..") (String.split_on_char '/' p)
let check_path p = if not (valid_path p) then invalid_arg "invalid relative path" else p
let save st =
  let refs = M.bindings st.refs |> List.map (fun (p, id) -> `List [`String p; `String id]) in
  let conflicts = M.bindings st.conflicts |> List.map (fun (p, c) -> `List [`String p; choice_json c.selected; jopt c.left_snapshot; jopt c.right_snapshot]) in
  let json = `Assoc ["left", `String st.left; "right", `String st.right; "serial", `Int st.serial; "refs", `List refs; "conflicts", `List conflicts] in
  let tmp = metadata st ^ ".tmp" in
  write_file tmp (Yojson.Basic.to_string json); Unix.rename tmp (metadata st)
let new_blob st data =
  st.serial <- st.serial + 1;
  let id = string_of_int st.serial in
  write_file (blob st id) data; id
let snap st = function None -> None | Some data -> Some (new_blob st data)
let content st = function None -> None | Some id -> Some (read_file (blob st id))
let field name json = match json with `Assoc fields -> (match List.assoc_opt name fields with Some v -> v | None -> failwith ("missing " ^ name)) | _ -> failwith "invalid metadata"
let open_state ~left ~right ~state_dir =
  let left = normalize_dir left and right = normalize_dir right in
  mkdir_p state_dir;
  let dir = normalize_dir state_dir in
  if inside left right || inside right left || inside left dir || inside right dir || inside dir left || inside dir right then invalid_arg "directories must be separate and non-nested";
  List.iter (fun p -> if (Unix.stat p).Unix.st_kind <> Unix.S_DIR then invalid_arg (p ^ " is not a directory")) [left; right; dir];
  mkdir_p (Filename.concat dir "blobs");
  let st = { left; right; dir; refs = M.empty; conflicts = M.empty; serial = 0 } in
  if Sys.file_exists (metadata st) then begin
    let j = Yojson.Basic.from_file (metadata st) in
    if json_string (field "left" j) <> left || json_string (field "right" j) <> right then failwith "state belongs to different directories";
    st.serial <- (match field "serial" j with `Int n when n >= 0 -> n | _ -> failwith "invalid serial");
    st.refs <- (match field "refs" j with `List xs -> List.fold_left (fun m -> function `List [p; id] -> M.add (check_path (json_string p)) (check_id (json_string id)) m | _ -> failwith "invalid reference") M.empty xs | _ -> failwith "invalid references");
    st.conflicts <- (match field "conflicts" j with `List xs -> List.fold_left (fun m -> function `List [p; c; l; r] -> let check = Option.map check_id in M.add (check_path (json_string p)) { selected = json_choice c; left_snapshot = check (json_opt l); right_snapshot = check (json_opt r) } m | _ -> failwith "invalid conflict") M.empty xs | _ -> failwith "invalid conflicts")
  end else save st;
  st
let scan root =
  let rec walk rel acc =
    let dir = if rel = "" then root else Filename.concat root rel in
    Sys.readdir dir |> Array.fold_left (fun acc name ->
      let p = if rel = "" then name else rel ^ "/" ^ name in
      match (Unix.lstat (Filename.concat root p)).Unix.st_kind with
      | Unix.S_DIR -> walk p acc
      | Unix.S_REG -> S.add p acc
      | _ -> acc) acc
  in walk "" S.empty
let current root path =
  let rec go base = function
    | [] -> None
    | [name] -> let p = Filename.concat base name in (try if (Unix.lstat p).Unix.st_kind = Unix.S_REG then Some (read_file p) else None with Unix.Unix_error (Unix.ENOENT, _, _) -> None)
    | name :: rest -> let p = Filename.concat base name in (try if (Unix.lstat p).Unix.st_kind = Unix.S_DIR then go p rest else None with Unix.Unix_error (Unix.ENOENT, _, _) -> None)
  in go root (String.split_on_char '/' path)
let classify st path l r =
  let reference = content st (M.find_opt path st.refs) in
  if l = r then Agree
  else if l = reference then (match r with None -> Delete_left | Some _ -> Copy_right_to_left)
  else if r = reference then (match l with None -> Delete_right | Some _ -> Copy_left_to_right)
  else
    let previous = M.find_opt path st.conflicts in
    let selected = match previous with Some c when c.selected <> None && content st c.left_snapshot = l && content st c.right_snapshot = r -> c.selected | _ -> None in
    let record = match previous, selected with Some c, Some _ -> c | _ -> { selected = None; left_snapshot = None; right_snapshot = None } in
    st.conflicts <- M.add path record st.conflicts;
    Conflict { path; choice = selected }
let plan st =
  let paths = S.union (scan st.left) (scan st.right) |> fun s -> M.fold (fun p _ s -> S.add p s) st.refs s |> fun s -> M.fold (fun p _ s -> S.add p s) st.conflicts s in
  let entries = S.elements paths |> List.map (fun path ->
    let action = classify st path (current st.left path) (current st.right path) in
    (match action with Conflict _ -> () | _ -> st.conflicts <- M.remove path st.conflicts);
    { path; action }) in
  save st; entries
let choose st ~path choice =
  ignore (check_path path);
  let entries = plan st in
  match List.find_opt (fun (e : plan_entry) -> e.path = path) entries with
  | Some { action = Conflict _; _ } ->
      let l = snap st (current st.left path) and r = snap st (current st.right path) in
      st.conflicts <- M.add path { selected = Some choice; left_snapshot = l; right_snapshot = r } st.conflicts;
      save st
  | _ -> invalid_arg "path is not currently in conflict"
let remove root path =
  let full = Filename.concat root path in
  try Unix.unlink full with Unix.Unix_error (Unix.ENOENT, _, _) -> ()
let put root path data =
  let full = Filename.concat root path in
  mkdir_p (Filename.dirname full);
  write_file full data
let apply st =
  let entries = plan st in
  List.map (fun (e : plan_entry) ->
    try
      let l = current st.left e.path and r = current st.right e.path in
      let action = match e.action with
        | Conflict { choice = Some Left; _ } -> (match l with None -> Delete_right | Some _ -> Copy_left_to_right)
        | Conflict { choice = Some Right; _ } -> (match r with None -> Delete_left | Some _ -> Copy_right_to_left)
        | a -> a in
      (match action with
       | Copy_left_to_right -> put st.right e.path (Option.get l)
       | Copy_right_to_left -> put st.left e.path (Option.get r)
       | Delete_left -> remove st.left e.path
       | Delete_right -> remove st.right e.path
       | Agree | Conflict _ -> ());
      match action with
      | Conflict c -> { path = e.path; action; outcome = "unresolved"; conflict = Some c }
      | _ ->
          let l' = current st.left e.path and r' = current st.right e.path in
          if l' <> r' then failwith "collections do not agree after operation";
          let new_ref = snap st l' in
          let old_refs = st.refs and old_conflicts = st.conflicts in
          st.refs <- (match new_ref with None -> M.remove e.path st.refs | Some id -> M.add e.path id st.refs);
          st.conflicts <- M.remove e.path st.conflicts;
          (try save st with exn -> st.refs <- old_refs; st.conflicts <- old_conflicts; raise exn);
          { path = e.path; action; outcome = "ok"; conflict = None }
    with exn ->
      let conflict = match M.find_opt e.path st.conflicts with None -> None | Some c -> Some { path = e.path; choice = c.selected } in
      { path = e.path; action = e.action; outcome = Printexc.to_string exn; conflict }) entries
