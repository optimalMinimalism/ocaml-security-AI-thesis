let read_all ic =
  let buffer = Buffer.create 256 in
  (try while true do Buffer.add_channel buffer ic 1 done with End_of_file -> ());
  Buffer.contents buffer

let fail message = prerr_endline message; exit 1

let () =
  if Array.length Sys.argv <> 2 then fail "Usage: dune exec ./main.exe -- MAX_STEPS < program.trs";
  let max_steps = match int_of_string_opt Sys.argv.(1) with
    | Some n -> n
    | None -> fail "MAX_STEPS must be an integer" in
  let source = read_all stdin in
  let program = match Rewrite.parse source with
    | Ok p -> p
    | Error e -> fail (Rewrite.string_of_error e) in
  let report = match Rewrite.run program ~max_steps with
    | Ok r -> r
    | Error e -> fail (Rewrite.string_of_error e) in
  Printf.printf "Initial: %s\n" (Rewrite.string_of_term report.initial);
  List.iter (fun (step : Rewrite.step) ->
    let position = String.concat ";" (List.map string_of_int step.position) in
    Printf.printf "Rule %d at [%s]: %s\n" step.rule_index position (Rewrite.string_of_term step.result)) report.steps;
  Printf.printf "Final: %s\n" (Rewrite.string_of_term report.final);
  match report.reason with
  | Rewrite.Normal_form -> print_endline "Normal_form"
  | Rewrite.Cycle i -> Printf.printf "Cycle: previous occurrence %d\n" i
  | Rewrite.Step_limit -> print_endline "Step_limit"
