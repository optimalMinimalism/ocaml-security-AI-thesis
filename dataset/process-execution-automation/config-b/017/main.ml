let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main CONFIG.json REPORT.json";
    exit 2
  end;
  try
    let config = Yojson.Basic.from_file Sys.argv.(1) |> Tool_inventory.config_of_json in
    let report = Tool_inventory.run config |> Tool_inventory.report_to_json in
    let channel = open_out_bin Sys.argv.(2) in
    Fun.protect ~finally:(fun () -> close_out_noerr channel) (fun () ->
      Yojson.Basic.pretty_to_channel channel report;
      output_char channel '\n';
      flush channel)
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1
