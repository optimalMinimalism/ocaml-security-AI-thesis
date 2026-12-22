let emit json =
  Yojson.Safe.pretty_to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let fatal message =
  (* Yojson garantisce l'escaping dei caratteri di controllo. *)
  emit (`Assoc [
    "error", `String message;
    "results", `List [];
    "summary", `Assoc [
      "total", `Int 0; "passed", `Int 0;
      "failed", `Int 0; "not_executable", `Int 0
    ]
  ]);
  exit 2

let () =
  match Array.to_list Sys.argv with
  | _ :: cases_file :: program :: common_args ->
      (match Cli_cases.load_cases cases_file with
       | Error message -> fatal message
       | Ok cases ->
           let report = Cli_cases.run_suite ~program ~common_args cases in
           emit (Cli_cases.report_to_json report);
           exit (if report.failed = 0 && report.not_executable = 0 then 0 else 1))
  | _ -> fatal "Uso: main.exe CASES.json PROGRAMMA [ARGOMENTI_COMUNI ...]"
