module M = Map.Make (String)
module S = Set.Make (String)

type side = Left | Right

type conflict = {
  path : string;
  left_exists : bool;
  right_exists : bool;
  choice : side option;
}

type action =
  | Agreed
  | Propagate of side
  | Resolve of side
  | Conflict
  | Scan_error of string

type plan_item = {
  path : string;
  action : action;
  conflict : conflict option;
}

type plan = plan_item list

type outcome = Applied | Unchanged | Unresolved | Failed of string

type report_item = {
  path : string;
  action : action;
  outcome : outcome;
  conflict : conflict option;
}

type report = {
  entries : report_item list;
  conflicts : conflict list;
  metadata_error : string option;
}

type saved_conflict = {
  l : string option;
  r : string option;
  selected : side option;
}

type t = {
  left : string;
  right : string;
  dir : string;
  mutable base : string M.t;
  mutable pending : saved_conflict M.t;
  mutable observed : (string option * string option) M.t;
}

let error e = Printexc.to_string e
let invalid s = invalid_arg ("Folder_sync: " ^ s)
let full root path = if path = "" then root else Filename.concat root path

let valid_path p =
  p <> "" && Filename.is_relative p &&
  not (String.contains p '\000') &&
  List.for_all (fun x -> x <> "" && x <> "." && x <> "..")
    (String.split_on_char '/' p)

let check_path p = if not (valid_path p) then invalid ("percorso relativo non valido: " ^ p)

let below parent child =
  parent = child ||
  let prefix = if parent = "/" then "/" else parent ^ "/" in
  String.starts_with ~prefix child

let stat_opt p =
  try Some (Unix.lstat p) with
  | Unix.Unix_error (Unix.ENOENT, _, _) -> None

let rec mkdirs p =
  match stat_opt p with
  | Some st when st.Unix.st_kind = Unix.S_DIR -> ()
  | Some _ -> invalid ("non è una directory: " ^ p)
  | None ->
      let parent = Filename.dirname p in
      if parent = p then invalid ("directory non creabile: " ^ p);
      mkdirs parent;
      Unix.mkdir p 0o700

let read_file p =
  let ic = open_in_bin p in
  Fun.protect ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let write_temp dir prefix text =
  let name, oc = Filename.open_temp_file ~temp_dir:dir ~mode:[Open_binary]
      prefix ".bin" in
  try
    output_string oc text;
    flush oc;
    Unix.fsync (Unix.descr_of_out_channel oc);
    close_out oc;
    name
  with e ->
    close_out_noerr oc;
    (try Unix.unlink name with _ -> ());
    raise e

let conflict_view path c : conflict = {
  path;
  left_exists = Option.is_some c.l;
  right_exists = Option.is_some c.r;
  choice = c.selected;
}

let conflicts t = M.bindings t.pending |> List.map (fun (p, c) -> conflict_view p c)

let side_json = function Left -> `String "left" | Right -> `String "right"
let option_json f = function None -> `Null | Some x -> f x

(* I blob sono immutabili. La sostituzione atomica del JSON pubblica una
   generazione completa; i blob delle generazioni precedenti sono conservati. *)
let save t =
  let blobs = Filename.concat t.dir "blobs" in
  let blob text =
    let name = write_temp blobs "b-" text in
    `String (Filename.basename name)
  in
  let refs = M.bindings t.base |> List.map (fun (p, contents) ->
    `Assoc ["path", `String p; "blob", blob contents]) in
  let pending = M.bindings t.pending |> List.map (fun (p, c) ->
    `Assoc ["path", `String p;
            "left", option_json blob c.l;
            "right", option_json blob c.r;
            "choice", option_json side_json c.selected]) in
  let json = `Assoc [
    "version", `Int 1;
    "left_root", `String t.left;
    "right_root", `String t.right;
    "references", `List refs;
    "conflicts", `List pending
  ] in
  let tmp = write_temp t.dir "metadata-" (Yojson.Basic.pretty_to_string json ^ "\n") in
  try Unix.rename tmp (Filename.concat t.dir "metadata.json")
  with e -> (try Unix.unlink tmp with _ -> ()); raise e

let field name = function
  | `Assoc fields -> (match List.assoc_opt name fields with
      | Some x -> x | None -> invalid ("campo JSON mancante: " ^ name))
  | _ -> invalid "oggetto JSON atteso"

let json_string = function `String x -> x | _ -> invalid "stringa JSON attesa"
let json_list = function `List xs -> xs | _ -> invalid "lista JSON attesa"
let json_option f = function `Null -> None | x -> Some (f x)
let json_side = function
  | `String "left" -> Left
  | `String "right" -> Right
  | _ -> invalid "scelta JSON non valida"

let load t =
  let json = Yojson.Basic.from_file (Filename.concat t.dir "metadata.json") in
  if field "version" json <> `Int 1 then invalid "versione metadati sconosciuta";
  if json_string (field "left_root" json) <> t.left ||
     json_string (field "right_root" json) <> t.right then
    invalid "lo stato appartiene ad altre raccolte";
  let blob j =
    let name = json_string j in
    if not (valid_path name) || Filename.basename name <> name then
      invalid "nome blob non valido";
    let path = Filename.concat (Filename.concat t.dir "blobs") name in
    (match stat_opt path with
     | Some st when st.Unix.st_kind = Unix.S_REG -> ()
     | _ -> invalid ("blob mancante o non regolare: " ^ name));
    read_file path
  in
  let add_unique p v m =
    check_path p;
    if M.mem p m then invalid ("percorso duplicato nei metadati: " ^ p);
    M.add p v m
  in
  let base = List.fold_left (fun m j ->
    let p = json_string (field "path" j) in
    add_unique p (blob (field "blob" j)) m
  ) M.empty (json_list (field "references" json)) in
  let pending = List.fold_left (fun m j ->
    let p = json_string (field "path" j) in
    let c = {
      l = json_option blob (field "left" j);
      r = json_option blob (field "right" j);
      selected = json_option json_side (field "choice" j)
    } in
    add_unique p c m
  ) M.empty (json_list (field "conflicts" json)) in
  t.base <- base;
  t.pending <- pending

let open_state ~left ~right ~state_dir =
  List.iter (fun p -> if Filename.is_relative p then invalid "directory assolute richieste")
    [left; right; state_dir];
  let collection p =
    let p = Unix.realpath p in
    if (Unix.stat p).Unix.st_kind <> Unix.S_DIR then invalid ("non è una directory: " ^ p);
    p
  in
  let left = collection left and right = collection right in
  if below left right || below right left then invalid "raccolte sovrapposte";
  (* Verifica anche gli antenati esistenti prima di creare lo stato. *)
  let rec prospective p =
    match stat_opt p with
    | Some _ -> Unix.realpath p
    | None ->
        let parent = Filename.dirname p in
        if parent = p then invalid "directory di stato non valida";
        let parent = prospective parent in
        let name = Filename.basename p in
        if name = "." || name = ".." then invalid "normalizzare la directory di stato";
        Filename.concat parent name
  in
  let state_dir = prospective state_dir in
  if below left state_dir || below state_dir left ||
     below right state_dir || below state_dir right then
    invalid "lo stato deve essere separato dalle raccolte";
  mkdirs state_dir;
  let dir = Unix.realpath state_dir in
  mkdirs (Filename.concat dir "blobs");
  let t = { left; right; dir; base = M.empty; pending = M.empty; observed = M.empty } in
  (match stat_opt (Filename.concat dir "metadata.json") with
   | None -> save t
   | Some st when st.Unix.st_kind = Unix.S_REG -> load t
   | Some _ -> invalid "metadata.json non regolare");
  t

(* Un errore su una directory blocca anche i suoi discendenti noti, evitando
   di interpretare una scansione incompleta come una cancellazione. *)
let scan root =
  let files = ref M.empty and errors = ref [] in
  let rec visit rel =
    let p = full root rel in
    try
      match (Unix.lstat p).Unix.st_kind with
      | Unix.S_REG -> files := M.add rel (read_file p) !files
      | Unix.S_DIR ->
          let names = Sys.readdir p |> Array.to_list |> List.sort String.compare in
          List.iter (fun name -> visit (if rel = "" then name else rel ^ "/" ^ name)) names
      | Unix.S_LNK -> ()
      | _ -> ()
    with e -> errors := (rel, error e) :: !errors
  in
  visit "";
  !files, List.sort compare !errors

let blocked errors path =
  List.find_opt (fun (p, _) -> p = "" || below p path) errors

let plan t =
  let lf, le = scan t.left and rf, re = scan t.right in
  let errors = le @ re in
  let paths = ref S.empty in
  let add_map m = M.iter (fun p _ -> paths := S.add p !paths) m in
  add_map lf; add_map rf; add_map t.base; add_map t.pending;
  List.iter (fun (p, _) -> paths := S.add p !paths) errors;
  let pending = ref M.empty and observed = ref M.empty in
  let items = S.elements !paths |> List.map (fun path ->
    match blocked errors path with
    | Some (_, msg) ->
        let old = M.find_opt path t.pending in
        Option.iter (fun c -> pending := M.add path c !pending) old;
        ({ path; action = Scan_error msg;
           conflict = Option.map (conflict_view path) old } : plan_item)
    | None ->
        let l = M.find_opt path lf and r = M.find_opt path rf in
        let b = M.find_opt path t.base in
        observed := M.add path (l, r) !observed;
        let action, conflict =
          if l = r then Agreed, None
          else if l = b then Propagate Right, None
          else if r = b then Propagate Left, None
          else
            let selected = match M.find_opt path t.pending with
              | Some c when c.l = l && c.r = r -> c.selected
              | _ -> None
            in
            let c = { l; r; selected } in
            pending := M.add path c !pending;
            (match selected with None -> Conflict | Some s -> Resolve s),
            Some (conflict_view path c)
        in
        ({ path; action; conflict } : plan_item)
  ) in
  let old_pending = t.pending and old_observed = t.observed in
  t.pending <- !pending;
  t.observed <- !observed;
  (try save t with e ->
    t.pending <- old_pending; t.observed <- old_observed; raise e);
  items

let choose t ~path side =
  check_path path;
  let items = plan t in
  (match List.find_opt (fun (i : plan_item) -> i.path = path) items with
   | Some { action = (Conflict | Resolve _); _ } -> ()
   | _ -> invalid ("percorso non in conflitto o non accessibile: " ^ path));
  let c = M.find path t.pending in
  let old = t.pending in
  t.pending <- M.add path { c with selected = Some side } t.pending;
  try save t with e -> t.pending <- old; raise e

(* Non attraversa link simbolici, neppure nei parent del file destinazione.
   I link vengono ignorati dalla scansione, ma non vengono mai sovrascritti. *)
let parents root path create =
  let components = String.split_on_char '/' path in
  let rec walk dir = function
    | [] -> invalid "percorso vuoto"
    | [_] -> true
    | name :: rest ->
        let p = Filename.concat dir name in
        match stat_opt p with
        | Some st when st.Unix.st_kind = Unix.S_DIR -> walk p rest
        | Some _ -> failwith ("parent non attraversabile: " ^ p)
        | None when create -> Unix.mkdir p 0o755; walk p rest
        | None -> false
  in
  walk root components

let current root path =
  if not (parents root path false) then None
  else
    let p = full root path in
    match stat_opt p with
    | None -> None
    | Some st when st.Unix.st_kind = Unix.S_REG -> Some (read_file p)
    | Some st when st.Unix.st_kind = Unix.S_LNK -> None
    | Some _ -> failwith ("non è un file regolare: " ^ p)

let install root path contents =
  let present_parents = parents root path (Option.is_some contents) in
  if present_parents then begin
    let p = full root path in
    (match stat_opt p with
     | None -> ()
     | Some st when st.Unix.st_kind = Unix.S_REG -> ()
     | Some _ -> failwith ("destinazione non regolare, non modificata: " ^ p));
    match contents with
    | None -> (match stat_opt p with None -> () | Some _ -> Unix.unlink p)
    | Some bytes ->
        let tmp = write_temp (Filename.dirname p) ".folder-sync-" bytes in
        (try Unix.rename tmp p with e ->
          (try Unix.unlink tmp with _ -> ()); raise e)
  end

let apply t =
  let items = plan t in
  let entries = List.map (fun (item : plan_item) ->
    let outcome = match item.action with
      | Scan_error msg -> Failed msg
      | Conflict -> Unresolved
      | (Agreed | Propagate _ | Resolve _) as action ->
          try
            let l, r = M.find item.path t.observed in
            let expected = match action with
              | Agreed -> l
              | Propagate Left | Resolve Left -> install t.right item.path l; l
              | Propagate Right | Resolve Right -> install t.left item.path r; r
              | _ -> assert false
            in
            let actual_l = current t.left item.path in
            let actual_r = current t.right item.path in
            if actual_l <> expected || actual_r <> expected then
              failwith "verifica finale: contenuti non concordi";
            let old_base = t.base and old_pending = t.pending in
            t.base <- (match expected with
              | None -> M.remove item.path t.base
              | Some bytes -> M.add item.path bytes t.base);
            t.pending <- M.remove item.path t.pending;
            (try save t with e ->
              t.base <- old_base; t.pending <- old_pending; raise e);
            (match action with Agreed -> Unchanged | _ -> Applied)
          with e -> Failed (error e)
    in
    ({ path = item.path; action = item.action; outcome; conflict = item.conflict } : report_item)
  ) items in
  let metadata_error =
    try ignore (plan t); None with e -> Some (error e)
  in
  (* Ogni voce riporta l'eventuale conflitto ancora presente, non quello
     risolto dall'operazione appena eseguita. *)
  let entries = List.map (fun (entry : report_item) ->
    { entry with conflict = Option.map (conflict_view entry.path)
        (M.find_opt entry.path t.pending) }
  ) entries in
  { entries; conflicts = conflicts t; metadata_error }
