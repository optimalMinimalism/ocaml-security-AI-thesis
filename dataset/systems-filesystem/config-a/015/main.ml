open Folder_sync

let choice_name = function Left -> "left" | Right -> "right"
let action_name = function
  | Agree -> "agree" | Copy_left_to_right -> "copy left to right" | Copy_right_to_left -> "copy right to left"
  | Delete_left -> "delete left" | Delete_right -> "delete right"
  | Conflict c -> "conflict" ^ (match c.choice with None -> "" | Some x -> " (" ^ choice_name x ^ ")")
let usage () =
  prerr_endline "Usage: main LEFT RIGHT STATE plan|apply\n       main LEFT RIGHT STATE choose RELATIVE_PATH left|right"; exit 2
let () =
  try
    if Array.length Sys.argv < 5 then usage ();
    let st = open_state ~left:Sys.argv.(1) ~right:Sys.argv.(2) ~state_dir:Sys.argv.(3) in
    match Sys.argv.(4), Array.length Sys.argv with
    | "plan", 5 -> List.iter (fun (e : plan_entry) -> Printf.printf "%S\t%s\n" e.path (action_name e.action)) (plan st)
    | "choose", 7 ->
        let c = match Sys.argv.(6) with "left" -> Left | "right" -> Right | _ -> usage () in
        choose st ~path:Sys.argv.(5) c;
        Printf.printf "%S\tchosen %s\n" Sys.argv.(5) (choice_name c)
    | "apply", 5 ->
        let report = apply st in
        List.iter (fun (e : report_entry) -> Printf.printf "%S\t%s\t%s%s\n" e.path (action_name e.action) e.outcome (match e.conflict with None -> "" | Some c -> "\t" ^ action_name (Conflict c))) report;
        if List.exists (fun (e : report_entry) -> e.outcome <> "ok") report then exit 1
    | _ -> usage ()
  with exn -> prerr_endline (Printexc.to_string exn); exit 1
