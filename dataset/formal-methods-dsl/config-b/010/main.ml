open Protocol
let source = "channel inbox capacity 1;\nprocess sender { state ready initial; state done final; step ready -> done : send inbox ping; }\nprocess receiver { state waiting initial; state done final; step waiting -> done : recv inbox ping; }\n"
let show_error e = Printf.eprintf "Error %s%s: %s\n" e.kind (match e.offset with None -> "" | Some n -> Printf.sprintf " at offset %d" n) e.detail
let show_result name = function
  | Absent -> Printf.printf "%s: Absent\n" name
  | Unknown -> Printf.printf "%s: Unknown\n" name
  | Found p ->
      Printf.printf "%s: Found\n  configurations: %s\n" name (String.concat " -> " (List.map string_of_int p.configurations));
      List.iter (fun s -> Printf.printf "  %s transition %d\n" s.process s.transition) p.steps
let () =
  match parse source with
  | Error e -> show_error e; exit 1
  | Ok model ->
      match explore model ~goal:{states=["receiver","done"]; empty_channels=["inbox"]} ~max_configurations:10 with
      | Error e -> show_error e; exit 1
      | Ok report ->
          Printf.printf "Exploration: %s\n" (match report.status with Complete -> "Complete" | Interrupted -> "Interrupted");
          List.iter (fun c ->
            Printf.printf "Configuration %d: " c.id;
            List.iter (fun (p,s) -> Printf.printf "%s=%s " p s) c.states;
            List.iter (fun (ch,q) -> Printf.printf "%s=[%s] " ch (String.concat "," q)) c.queues;
            Printf.printf "completion=%b deadlock=%b goal=%b\n" c.completion c.deadlock c.matches_goal
          ) report.configurations;
          List.iter (fun e -> Printf.printf "Edge %d -> %d: %s transition %d\n" e.source e.target e.step.process e.step.transition) report.edges;
          show_result "Completion" report.completion;
          show_result "Deadlock" report.deadlock;
          show_result "Goal" report.goal
