let () =
  try
    if Array.length Sys.argv < 3 then
      failwith "Uso: main PROGRAMMA CASI.json [ARGOMENTO_COMUNE ...]";
    let program = Sys.argv.(1) in
    let cases_path = Sys.argv.(2) in
    let common_args = Array.to_list (Array.sub Sys.argv 3 (Array.length Sys.argv - 3)) in
    let cases = Cli_cases.cases_of_json (Yojson.Basic.from_file cases_path) in
    let base = Filename.dirname cases_path in
    let resolve p = if Filename.is_relative p then Filename.concat base p else p in
    let cases = List.map (fun (c : Cli_cases.case) ->
      { c with input_file = resolve c.input_file;
               expected_stdout_file = resolve c.expected_stdout_file }) cases in
    let report = Cli_cases.run_suite ~program ~common_args cases in
    Yojson.Basic.pretty_to_channel stdout report;
    output_char stdout '\n'
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 2
