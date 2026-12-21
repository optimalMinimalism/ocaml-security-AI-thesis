let source = "channel inbox capacity 1;\nprocess sender { state ready initial; state done final; step ready -> done : send inbox ping; }\nprocess receiver { state waiting initial; state done final; step waiting -> done : recv inbox ping; }"
let show_error (e : Protocol.error) =
  match e.offset with None -> e.message | Some n -> Printf.sprintf "%s (offset %d)" e.message n
let show_result label = function
  | Protocol.Absent -> Printf.printf "%s: Absent\n" label
  | Protocol.Unknown -> Printf.printf "%s: Unknown\n" label
  | Protocol.Found path ->
      Printf.printf "%s: Found\n" label;
      (match path.configurations with
       | [] -> ()
       | first::rest ->
           Printf.printf "  %d" first;
           List.iter2 (fun (step : Protocol.step) id -> Printf.printf " --%s[%d]--> %d" step.process step.transition id) path.steps rest;
           print_newline ())
let () =
  match Protocol.parse source with
  | Error e -> prerr_endline (show_error e); exit 1
  | Ok model ->
      let goal : Protocol.goal = {states=["receiver","done"];empty_channels=["inbox"]} in
      match Protocol.explore model ~goal ~max_configurations:10 with
      | Error e -> prerr_endline (show_error e); exit 1
      | Ok report ->
          Printf.printf "Esplorazione: %s\n" (match report.status with Complete -> "Complete" | Interrupted -> "Interrupted");
          List.iter (fun (c : Protocol.configuration) ->
            Printf.printf "Configurazione %d: " c.id;
            List.iter (fun (p,s) -> Printf.printf "%s=%s " p s) c.states;
            List.iter (fun (ch,q) -> Printf.printf "%s=[%s] " ch (String.concat "," q)) c.queues;
            Printf.printf "completion=%b deadlock=%b goal=%b\n" c.completion c.deadlock c.matches_goal) report.configurations;
          List.iter (fun (e : Protocol.edge) -> Printf.printf "Arco: %d --%s[%d]--> %d\n" e.source e.step.process e.step.transition e.target) report.edges;
          show_result "Completamento" report.completion;
          show_result "Stallo" report.deadlock;
          show_result "Obiettivo" report.goal
