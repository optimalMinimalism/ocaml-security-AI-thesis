let report_error = function
  | Temporal.Syntax_error { offset; message } ->
      Printf.eprintf "Errore sintattico all'offset %d: %s\n" offset message;
      exit 1
  | Temporal.Empty_trace ->
      Printf.eprintf "Errore: la traccia è vuota\n";
      exit 1

let () =
  let source = "(G (F ready))" in
  let trace = [["ready"]; []; ["ready"]] in
  match Temporal.parse source with
  | Error error -> report_error error
  | Ok formula ->
      match Temporal.evaluate formula trace with
      | Error error -> report_error error
      | Ok evaluation ->
          let contents =
            evaluation.values
            |> Array.to_list
            |> List.map string_of_bool
            |> String.concat "; "
          in
          Printf.printf "Formula: %s\n" source;
          Printf.printf "Valori: [%s]\n" contents;
          Printf.printf "Valore iniziale: %b\n" evaluation.initial;
          assert (evaluation.values = [|true; true; true|]);
          assert evaluation.initial
