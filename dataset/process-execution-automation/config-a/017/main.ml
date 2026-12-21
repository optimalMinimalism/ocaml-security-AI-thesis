let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Usage: main.exe CONFIG.json REPORT.json";
    exit 2
  end;
  try
    let config = Yojson.Basic.from_file Sys.argv.(1) |> Tool_inventory.config_of_json in
    let report = Tool_inventory.run config |> Tool_inventory.report_to_json in
    Yojson.Basic.to_file Sys.argv.(2) report
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1
