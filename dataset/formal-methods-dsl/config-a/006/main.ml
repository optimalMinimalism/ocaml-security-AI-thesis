let () =
  let formula = "(G (F ready))" in
  let trace = [["ready"]; []; ["ready"]] in
  match Temporal.parse formula with
  | Error (Temporal.Syntax_error { offset; message }) ->
      Printf.eprintf "Errore sintattico al carattere %d: %s\n" offset message;
      exit 1
  | Error Temporal.Empty_trace ->
      prerr_endline "Traccia vuota";
      exit 1
  | Ok parsed ->
      match Temporal.evaluate parsed trace with
      | Error Temporal.Empty_trace ->
          prerr_endline "Traccia vuota";
          exit 1
      | Error (Temporal.Syntax_error { offset; message }) ->
          Printf.eprintf "Errore sintattico al carattere %d: %s\n" offset message;
          exit 1
      | Ok result ->
          let values = Array.to_list result.values |> List.map string_of_bool in
          Printf.printf "Valori: [%s]\nValore iniziale: %b\n"
            (String.concat "; " values) result.initial
