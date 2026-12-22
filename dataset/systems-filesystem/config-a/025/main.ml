open Folder_sync

let side = function
  | "left" -> Left
  | "right" -> Right
  | _ -> invalid_arg "Choice must be left or right"

let side_json = function Left -> `String "left" | Right -> `String "right"
let choice_json = function
  | None -> `Null
  | Some c -> side_json c.selected

let conflict_json (c : conflict) =
  `Assoc ["path", `String c.path;
          "left_present", `Bool c.left_present;
          "right_present", `Bool c.right_present;
          "choice", choice_json c.choice]

let action_json = function
  | Agree -> `Assoc ["kind", `String "agree"]
  | Copy s -> `Assoc ["kind", `String "copy"; "from", side_json s]
  | Delete s -> `Assoc ["kind", `String "delete"; "on", side_json s]
  | Conflict -> `Assoc ["kind", `String "conflict"]
  | Unreadable e -> `Assoc ["kind", `String "unreadable"; "error", `String e]

let outcome_json = function
  | Applied -> `String "applied"
  | Already_agreed -> `String "already_agreed"
  | Blocked -> `String "blocked"
  | Failed e -> `Assoc ["status", `String "failed"; "error", `String e]

let print json = print_endline (Yojson.Basic.pretty_to_string json)

let usage () =
  prerr_endline "Usage: main.exe LEFT_ABS RIGHT_ABS STATE_ABS plan|apply";
  prerr_endline "       main.exe LEFT_ABS RIGHT_ABS STATE_ABS choose REL_PATH left|right";
  exit 2

let () =
  try
    if Array.length Sys.argv < 5 then usage ();
    let command = Sys.argv.(4) in
    if not ((command = "plan" || command = "apply") && Array.length Sys.argv = 5
            || command = "choose" && Array.length Sys.argv = 7) then usage ();
    let t = open_state ~left:Sys.argv.(1) ~right:Sys.argv.(2)
        ~state_dir:Sys.argv.(3) in
    match command with
    | "plan" ->
        let p = plan t in
        print (`Assoc [
            "items", `List (List.map (fun (i : plan_item) ->
                `Assoc ["path", `String i.path; "action", action_json i.action]) p.items);
            "conflicts", `List (List.map conflict_json p.conflicts)])
    | "choose" ->
        let c = choose t ~path:Sys.argv.(5) (side Sys.argv.(6)) in
        print (conflict_json c)
    | "apply" ->
        let r = apply t in
        print (`Assoc [
            "results", `List (List.map (fun (i : report_item) ->
                `Assoc ["path", `String i.path; "action", action_json i.action;
                        "outcome", outcome_json i.outcome;
                        "conflict", (match i.conflict with None -> `Null
                                     | Some c -> conflict_json c)]) r.results);
            "remaining", `List (List.map conflict_json r.remaining)]);
        if List.exists (fun (i : report_item) ->
            match i.outcome with Failed _ -> true | _ -> false) r.results then exit 1;
        if r.remaining <> [] then exit 3
    | _ -> usage ()
  with exn ->
    print (`Assoc ["error", `String (Printexc.to_string exn)]);
    exit 1
