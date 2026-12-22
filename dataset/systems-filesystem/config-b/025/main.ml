open Folder_sync

let side = function Left -> `String "left" | Right -> `String "right"
let opt f = function None -> `Null | Some x -> f x

let conflict (c : conflict) = `Assoc [
  "path", `String c.path;
  "left_exists", `Bool c.left_exists;
  "right_exists", `Bool c.right_exists;
  "choice", opt side c.choice
]

let action = function
  | Agreed -> `Assoc ["kind", `String "agreed"]
  | Propagate s -> `Assoc ["kind", `String "propagate"; "source", side s]
  | Resolve s -> `Assoc ["kind", `String "resolve"; "source", side s]
  | Conflict -> `Assoc ["kind", `String "conflict"]
  | Scan_error e -> `Assoc ["kind", `String "scan_error"; "error", `String e]

let plan_item (i : plan_item) = `Assoc [
  "path", `String i.path;
  "action", action i.action;
  "conflict", opt conflict i.conflict
]

let plan_json items =
  let conflicts = List.filter_map (fun (i : plan_item) -> i.conflict) items in
  `Assoc ["plan", `List (List.map plan_item items);
          "conflicts", `List (List.map conflict conflicts)]

let outcome = function
  | Applied -> `Assoc ["status", `String "applied"]
  | Unchanged -> `Assoc ["status", `String "unchanged"]
  | Unresolved -> `Assoc ["status", `String "unresolved"]
  | Failed e -> `Assoc ["status", `String "failed"; "error", `String e]

let report_item (i : report_item) = `Assoc [
  "path", `String i.path;
  "action", action i.action;
  "outcome", outcome i.outcome;
  "conflict", opt conflict i.conflict
]

let report (r : report) = `Assoc [
  "operations", `List (List.map report_item r.entries);
  "conflicts", `List (List.map conflict r.conflicts);
  "metadata_error", opt (fun e -> `String e) r.metadata_error
]

let print json =
  Yojson.Basic.pretty_to_channel stdout json;
  print_newline ()

let usage () =
  prerr_endline "Uso: main.exe LEFT_ASSOLUTA RIGHT_ASSOLUTA STATO_ASSOLUTO plan|apply";
  prerr_endline "     main.exe LEFT_ASSOLUTA RIGHT_ASSOLUTA STATO_ASSOLUTO choose PERCORSO_RELATIVO left|right";
  exit 2

let () =
  try
    let args = Array.to_list Sys.argv |> List.tl in
    let left, right, state_dir, command = match args with
      | l :: r :: s :: command -> l, r, s, command
      | _ -> usage ()
    in
    (match command with
     | ["plan"] | ["apply"] | ["choose"; _; "left"] | ["choose"; _; "right"] -> ()
     | _ -> usage ());
    let t = open_state ~left ~right ~state_dir in
    match command with
    | ["plan"] ->
        let items = plan t in
        print (plan_json items);
        if List.exists (fun (i : plan_item) -> match i.action with
          | Scan_error _ -> true | _ -> false) items then exit 1
    | ["choose"; path; selection] ->
        choose t ~path (if selection = "left" then Left else Right);
        print (plan_json (plan t))
    | ["apply"] ->
        let r = apply t in
        print (report r);
        if r.metadata_error <> None ||
           List.exists (fun (i : report_item) -> match i.outcome with
             | Failed _ -> true | _ -> false) r.entries then exit 1
        else if r.conflicts <> [] then exit 3
    | _ -> usage ()
  with e ->
    print (`Assoc ["error", `String (Printexc.to_string e)]);
    exit 1
