let () =
  if Array.length Sys.argv <> 3 then (
    Printf.eprintf "Uso: %s CONFIG.json RAPPORTO.json\n" Sys.argv.(0);
    exit 2);
  try
    let json = Yojson.Safe.from_file Sys.argv.(1) in
    let config =
      match Tool_inventory.config_of_json json with
      | Ok config -> config
      | Error message -> failwith message
    in
    let report = Tool_inventory.run config in
    let output = open_out_bin Sys.argv.(2) in
    Fun.protect
      ~finally:(fun () -> close_out_noerr output)
      (fun () ->
        Yojson.Safe.pretty_to_channel output
          (Tool_inventory.report_to_json report);
        output_char output '\n';
        flush output)
  with exn ->
    Printf.eprintf "Errore: %s\n" (Printexc.to_string exn);
    exit 1
