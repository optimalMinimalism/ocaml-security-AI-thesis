open Folder_sync

let choice = function Left -> "left" | Right -> "right"
let conflict c = `Assoc ["path", `String c.path; "choice", (match c.choice with None -> `Null | Some x -> `String (choice x))]
let action = function
  | Agree -> "agree" | Copy_left_to_right -> "copy_left_to_right" | Copy_right_to_left -> "copy_right_to_left"
  | Delete_left -> "delete_left" | Delete_right -> "delete_right" | Conflict _ -> "conflict"
let entry (e : plan_entry) = `Assoc ["path", `String e.path; "action", `String (action e.action); "conflict", (match e.action with Conflict c -> conflict c | _ -> `Null)]
let report_entry (e : report_entry) = `Assoc ["path", `String e.path; "action", `String (action e.action); "outcome", (match e.outcome with Applied -> `String "applied" | Unresolved -> `String "unresolved" | Failed m -> `Assoc ["error", `String m]); "conflict", (match e.action with Conflict c -> conflict c | _ -> `Null)]
let print j = print_endline (Yojson.Basic.pretty_to_string j)
let usage () = failwith "usage: main LEFT RIGHT STATE (plan | apply | choose RELATIVE_PATH left|right)"
let () =
  try
    if Array.length Sys.argv < 5 then usage ();
    let s = open_state ~left:Sys.argv.(1) ~right:Sys.argv.(2) ~state_dir:Sys.argv.(3) in
    match Sys.argv.(4), Array.length Sys.argv with
    | "plan", 5 -> print (`List (List.map entry (plan s)))
    | "choose", 7 ->
        let c = match Sys.argv.(6) with "left" -> Left | "right" -> Right | _ -> usage () in
        choose s ~path:Sys.argv.(5) c;
        print (`List (List.map entry (plan s)))
    | "apply", 5 -> let r = apply s in print (`Assoc ["entries", `List (List.map report_entry r.entries); "conflicts", `List (List.map conflict r.conflicts)])
    | _ -> usage ()
  with e -> prerr_endline (Printexc.to_string e); exit 1
