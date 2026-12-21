open Protocol

let source = {|channel inbox capacity 1;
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

let action_text = function
  | Tau -> "tau"
  | Send (c,m) -> "send " ^ c ^ " " ^ m
  | Recv (c,m) -> "recv " ^ c ^ " " ^ m

let print_configuration (c : configuration) =
  let states = List.map (fun (p,s) -> p ^ "=" ^ s) c.states in
  let channels = List.map (fun (ch,q) -> ch ^ "=[" ^ String.concat "," q ^ "]") c.channels in
  Printf.printf "  #%d %s; %s\n" c.id (String.concat ", " states)
    (String.concat ", " channels)

let print_edge (e : edge) =
  Printf.printf "  #%d -> #%d: %s[%d] %s\n" e.source e.target
    e.process e.transition_index (action_text e.action)

let print_search name = function
  | Absent -> Printf.printf "%s: Absent\n" name
  | Unknown -> Printf.printf "%s: Unknown\n" name
  | Found p ->
      Printf.printf "%s: Found (%d passi)\n" name (List.length p.steps);
      List.iter print_configuration p.configurations;
      List.iter print_edge p.steps

let die e = prerr_endline (string_of_error e); exit 1

let () =
  match parse source with
  | Error e -> die e
  | Ok model ->
      let goal = {process_states=["receiver","done"]; empty_channels=["inbox"]} in
      match explore model ~goal ~max_configurations:10 with
      | Error e -> die e
      | Ok r ->
          Printf.printf "Esplorazione: %s\nConfigurazioni: %d; archi: %d\n"
            (match r.status with Complete -> "Complete" | Interrupted -> "Interrupted")
            (List.length r.configurations) (List.length r.edges);
          List.iter (fun (v : classification) ->
            print_configuration v.configuration;
            Printf.printf "    completamento=%b stallo=%b obiettivo=%b\n"
              v.completion v.deadlock v.satisfies_goal) r.configurations;
          List.iter print_edge r.edges;
          print_search "Completamento" r.completion;
          print_search "Stallo" r.deadlock;
          print_search "Obiettivo" r.goal
