open Rewrite

let fail message = prerr_endline message; exit 1

let read_all ic =
  let buffer = Buffer.create 256 in
  (try while true do Buffer.add_channel buffer ic 1 done with End_of_file -> ());
  Buffer.contents buffer

let () =
  if Array.length Sys.argv <> 2 then fail "Usage: dune exec ./main.exe -- MAX_STEPS < program.txt";
  let max_steps = match int_of_string_opt Sys.argv.(1) with
    | Some n -> n
    | None -> fail "MAX_STEPS must be an integer" in
  let source = read_all stdin in
  let program = match parse source with Ok p -> p | Error e -> fail (string_of_error e) in
  let report = match run program ~max_steps with Ok r -> r | Error e -> fail (string_of_error e) in
  Printf.printf "Initial: %s\n" (string_of_term report.initial);
  List.iteri (fun i step ->
    let position = String.concat ";" (List.map string_of_int step.position) in
    Printf.printf "Step %d: rule %d at [%s] -> %s\n" (i + 1) step.rule_index position (string_of_term step.result)
  ) report.steps;
  Printf.printf "Final: %s\n" (string_of_term report.final);
  (match report.reason with
   | Normal_form -> print_endline "Reason: Normal_form"
   | Cycle index -> Printf.printf "Reason: Cycle (previous occurrence: %d)\n" index
   | Step_limit -> print_endline "Reason: Step_limit")
