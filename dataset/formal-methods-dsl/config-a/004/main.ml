let read_all channel =
  let buffer = Buffer.create 4096 in
  let chunk = Bytes.create 4096 in
  let rec loop () =
    let count = input channel chunk 0 (Bytes.length chunk) in
    if count > 0 then (Buffer.add_subbytes buffer chunk 0 count; loop ())
  in
  loop ();
  Buffer.contents buffer

let die message = prerr_endline message; exit 1

let () =
  if Array.length Sys.argv <> 3 then
    die "Uso: main.exe FILE|- MAX_STEPS";
  let max_steps = match int_of_string_opt Sys.argv.(2) with
    | Some n -> n
    | None -> die "MAX_STEPS deve essere un intero rappresentabile"
  in
  let source =
    try
      if Sys.argv.(1) = "-" then read_all stdin
      else
        let channel = open_in_bin Sys.argv.(1) in
        Fun.protect ~finally:(fun () -> close_in_noerr channel)
          (fun () -> read_all channel)
    with Sys_error message -> die message
  in
  let program = match Rewrite.parse source with
    | Ok program -> program
    | Error error -> die (Rewrite.string_of_error error)
  in
  let report = match Rewrite.run program ~max_steps with
    | Ok report -> report
    | Error error -> die (Rewrite.string_of_error error)
  in
  Printf.printf "0: %s\n" (Rewrite.string_of_term report.initial);
  List.iteri (fun index (step : Rewrite.step) ->
    let position = "[" ^ String.concat ";" (List.map string_of_int step.position) ^ "]" in
    Printf.printf "%d: rule=%d position=%s -> %s\n"
      (index + 1) step.rule_index position (Rewrite.string_of_term step.result)) report.steps;
  Printf.printf "Finale: %s\n" (Rewrite.string_of_term report.final);
  let reason = match report.reason with
    | Rewrite.Normal_form -> "Normal_form"
    | Rewrite.Cycle index -> Printf.sprintf "Cycle %d" index
    | Rewrite.Step_limit -> "Step_limit"
  in
  Printf.printf "Arresto: %s\n" reason
