let read_channel channel =
  let buffer = Buffer.create 4096 in
  let bytes = Bytes.create 4096 in
  let rec loop () =
    let count = input channel bytes 0 (Bytes.length bytes) in
    if count > 0 then begin
      Buffer.add_subbytes buffer bytes 0 count;
      loop ()
    end
  in
  loop ();
  Buffer.contents buffer

let read_source path =
  if path = "-" then read_channel stdin
  else
    let channel = open_in_bin path in
    Fun.protect ~finally:(fun () -> close_in_noerr channel)
      (fun () -> read_channel channel)

let fail message =
  prerr_endline message;
  exit 1

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main.exe FILE|- MAX_STEPS";
    exit 2
  end;
  let max_steps =
    match int_of_string_opt Sys.argv.(2) with
    | Some value -> value
    | None -> fail "MAX_STEPS deve essere un intero rappresentabile."
  in
  let source =
    try read_source Sys.argv.(1)
    with Sys_error message -> fail message
  in
  let program =
    match Rewrite.parse source with
    | Ok program -> program
    | Error error -> fail (Rewrite.error_to_string error)
  in
  match Rewrite.run program ~max_steps with
  | Error error -> fail (Rewrite.error_to_string error)
  | Ok report ->
      Printf.printf "Iniziale: %s\n" (Rewrite.term_to_string report.initial);
      List.iteri
        (fun i (step : Rewrite.step) ->
          let position =
            "[" ^ String.concat ";" (List.map string_of_int step.position) ^ "]"
          in
          Printf.printf "%d: regola %d, posizione %s -> %s\n"
            (i + 1) step.rule_index position
            (Rewrite.term_to_string step.result_term))
        report.steps;
      Printf.printf "Finale: %s\n" (Rewrite.term_to_string report.final);
      let reason =
        match report.reason with
        | Rewrite.Normal_form -> "Normal_form"
        | Rewrite.Cycle previous -> Printf.sprintf "Cycle %d" previous
        | Rewrite.Step_limit -> "Step_limit"
      in
      Printf.printf "Arresto: %s\n" reason
