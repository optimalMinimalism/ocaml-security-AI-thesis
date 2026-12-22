let main () =
  if Array.length Sys.argv <> 3 then begin
    Printf.eprintf "Uso: %s CONFIG.json RAPPORTO.json\n" Sys.argv.(0);
    2
  end else
    try
      let json = Yojson.Safe.from_file Sys.argv.(1) in
      match Tool_inventory.configuration_of_json json with
      | Error message ->
          Printf.eprintf "Configurazione non valida: %s\n" message;
          2
      | Ok configuration ->
          let report = Tool_inventory.run configuration in
          let output = open_out_bin Sys.argv.(2) in
          Fun.protect ~finally:(fun () -> close_out_noerr output)
            (fun () ->
              Yojson.Safe.pretty_to_channel output
                (Tool_inventory.report_to_json report);
              output_char output '\n';
              flush output);
          0
    with exn ->
      Printf.eprintf "Errore: %s\n" (Printexc.to_string exn);
      1

let () = exit (main ())
