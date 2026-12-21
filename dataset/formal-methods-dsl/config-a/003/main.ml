let source = {|place pending capacity 1 initial 1;
place done capacity 1 initial 0;
transition finish consume {pending:1} produce {done:1};
|}

let abort error =
  prerr_endline (Petri.string_of_error error);
  exit 1

let () =
  let net = match Petri.parse source with
    | Ok net -> net
    | Error error -> abort error
  in
  match Petri.explore net ~max_depth:1 ~target:["pending", 0; "done", 1] with
  | Error error -> abort error
  | Ok report ->
      List.iter (fun (node : Petri.node) ->
        let marking = node.marking
          |> List.map (fun (name, value) -> Printf.sprintf "%s=%d" name value)
          |> String.concat ", "
        in
        Printf.printf "Nodo %d (profondità %d): %s\n" node.id node.depth marking
      ) report.nodes;
      List.iter (fun (edge : Petri.edge) ->
        Printf.printf "%d --%s--> %d\n" edge.source edge.transition edge.destination
      ) report.edges;
      Printf.printf "Nodi senza mosse: [%s]\n"
        (String.concat "; " (List.map string_of_int report.deadlocks));
      match report.shortest_path with
      | None -> print_endline "Cammino: None"
      | Some labels -> Printf.printf "Cammino: Some [%s]\n"
          (String.concat "; " labels)
