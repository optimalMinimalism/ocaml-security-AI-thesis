let emit json =
  Yojson.Safe.pretty_to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let () =
  try
    if Array.length Sys.argv < 3 then
      raise (Cli_cases.Suite_error
        "Uso: main.exe CASI.json PROGRAMMA [ARGOMENTI_COMUNI ...]");
    let cases_file = Sys.argv.(1) in
    let program = Sys.argv.(2) in
    let common_args = Array.sub Sys.argv 3 (Array.length Sys.argv - 3) in
    let report = Cli_cases.run_suite ~program ~common_args ~cases_file in
    emit report;
    let open Yojson.Safe.Util in
    let summary = member "summary" report in
    let failed = to_int (member "failed" summary) in
    let unavailable = to_int (member "not_runnable" summary) in
    exit (if unavailable > 0 then 2 else if failed > 0 then 1 else 0)
  with exn ->
    let message = match exn with
      | Cli_cases.Suite_error message -> message
      | _ -> Printexc.to_string exn
    in
    emit (`Assoc ["error", `String message]);
    exit 2
