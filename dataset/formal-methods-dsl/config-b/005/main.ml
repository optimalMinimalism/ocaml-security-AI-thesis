open Protocol

let example = {|channel inbox capacity 1;
process sender {
  state ready initial;
  state done final;
  step ready -> done : send inbox ping;
}
process receiver {
  state waiting initial;
  state done final;
  step waiting -> done : recv inbox ping;
}
|}

let print_configuration (c : configuration) =
  let states = List.map (fun (p, s) -> p ^ "=" ^ s) c.states in
  let queues = List.map (fun (name, messages) ->
    name ^ "=[" ^ String.concat "," messages ^ "]"
  ) c.queues in
  Printf.printf "  #%d %s | %s | completamento=%b stallo=%b obiettivo=%b\n"
    c.id (String.concat " " states) (String.concat " " queues)
    c.completion c.deadlock c.satisfies_goal

let print_result name = function
  | Absent -> Printf.printf "%s: Absent\n" name
  | Unknown -> Printf.printf "%s: Unknown\n" name
  | Found path ->
      Printf.printf "%s: Found (%d passi), configurazioni %s\n"
        name (List.length path.steps)
        (String.concat " -> " (List.map (fun (c : configuration) -> string_of_int c.id) path.configurations));
      List.iter (fun e ->
        Printf.printf "  #%d -- %s[%d] --> #%d\n"
          e.source e.process e.transition_index e.target
      ) path.steps

let fatal error =
  prerr_endline (string_of_error error);
  exit 1

let () =
  let model = match parse example with Ok m -> m | Error e -> fatal e in
  let goal = { process_states = ["receiver", "done"]; empty_channels = ["inbox"] } in
  let report = match explore model ~goal ~max_configurations:10 with
    | Ok r -> r
    | Error e -> fatal e
  in
  Printf.printf "Esplorazione: %s\n"
    (match report.status with Complete -> "Complete" | Interrupted -> "Interrupted");
  Printf.printf "Configurazioni: %d; archi: %d\n"
    (List.length report.configurations) (List.length report.edges);
  List.iter print_configuration report.configurations;
  print_endline "Archi:";
  List.iter (fun e ->
    Printf.printf "  #%d -- %s[%d] --> #%d\n"
      e.source e.process e.transition_index e.target
  ) report.edges;
  print_result "Completamento" report.completion;
  print_result "Stallo" report.deadlock;
  print_result "Obiettivo" report.objective
