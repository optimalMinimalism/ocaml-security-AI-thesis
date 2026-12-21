let () =
  try
    if Array.length Sys.argv < 3 then invalid_arg "usage: main.exe PROGRAM CASES.json [COMMON_ARG ...]";
    let program = Sys.argv.(1) in
    let cases_file = Sys.argv.(2) in
    let common_args = Array.to_list (Array.sub Sys.argv 3 (Array.length Sys.argv - 3)) in
    let cases = Yojson.Safe.from_file cases_file |> Cli_cases.cases_of_json in
    let report = Cli_cases.run_suite ~program ~common_args cases in
    Yojson.Safe.pretty_to_channel stdout (Cli_cases.report_to_json report);
    output_char stdout '\n';
    flush stdout;
    if report.failed + report.unrunnable > 0 then exit 1
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 2
