let source = "place pending capacity 1 initial 1;\nplace done capacity 1 initial 0;\ntransition finish consume {pending:1} produce {done:1};\n"

let () =
  match Petri.parse source with
  | Error _ -> failwith "Errore nel DSL di esempio"
  | Ok net ->
      match Petri.explore net ~max_depth:1 ~target:[("pending", 0); ("done", 1)] with
      | Error _ -> failwith "Errore nei parametri di esplorazione"
      | Ok report ->
          match report.path with
          | None -> print_endline "Obiettivo non raggiunto"
          | Some path -> Printf.printf "Cammino: %s\n" (String.concat " -> " path)
