let print_error = function
  | Temporal.Empty_trace -> prerr_endline "Errore: traccia vuota"
  | Temporal.Syntax_error { offset; message } ->
      Printf.eprintf "Errore sintattico all'offset %d: %s\n" offset message

let () =
  let text = "(G (F ready))" in
  let trace = [["ready"]; []; ["ready"]] in
  match Temporal.parse text with
  | Error error -> print_error error; exit 1
  | Ok formula ->
      match Temporal.evaluate formula trace with
      | Error error -> print_error error; exit 1
      | Ok result ->
          Printf.printf "Formula: %s\nValori: [" text;
          Array.iteri (fun i value ->
            if i > 0 then print_string "; ";
            print_string (string_of_bool value)) result.values;
          Printf.printf "]\nValore iniziale: %b\n" result.initial
