let source =
  "place pending capacity 1 initial 1;\n\
   place done capacity 1 initial 0;\n\
   transition finish consume {pending:1} produce {done:1};\n"

let string_of_error = function
  | Petri.Syntax_error { offset; message } -> Printf.sprintf "syntax error at %d: %s" offset message
  | Petri.Duplicate_name { offset; name } -> Printf.sprintf "duplicate name %s at %d" name offset
  | Petri.Unknown_place { offset; name } -> Printf.sprintf "unknown place %s at %d" name offset
  | Petri.Duplicate_map_entry { offset; name } -> Printf.sprintf "duplicate map entry %s at %d" name offset
  | Petri.Initial_over_capacity { offset; name } -> Printf.sprintf "initial marking exceeds capacity for %s at %d" name offset
  | Petri.Negative_parameter { parameter; value } -> Printf.sprintf "negative parameter %s: %d" parameter value
  | Petri.Invalid_target message -> "invalid target: " ^ message

let () =
  match Petri.parse source with
  | Error e -> prerr_endline (string_of_error e); exit 1
  | Ok net ->
      match Petri.explore net ~max_depth:1 ~target:[("pending", 0); ("done", 1)] with
      | Error e -> prerr_endline (string_of_error e); exit 1
      | Ok report ->
          match report.path with
          | None -> print_endline "Target not reached"
          | Some steps -> Printf.printf "Path: %s\n" (String.concat " -> " steps)
