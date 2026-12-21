(* Dimostrazione: copia binaria; i file .fail simulano un errore. *)
let () =
  try
    if Array.length Sys.argv <> 4 || Sys.argv.(1) <> "--copy" then (
      prerr_endline "Uso: demo_converter --copy INPUT OUTPUT";
      exit 2);
    let source = Sys.argv.(2) and destination = Sys.argv.(3) in
    Printf.printf "Elaborazione: %s\n%!" source;
    if Filename.check_suffix source ".fail" then (
      prerr_endline "Errore dimostrativo richiesto";
      exit 3);
    let ic = open_in_bin source in
    Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
      let oc = open_out_bin destination in
      Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () ->
        let buffer = Bytes.create 65536 in
        let rec copy () =
          match input ic buffer 0 (Bytes.length buffer) with
          | 0 -> flush oc
          | count -> output oc buffer 0 count; copy ()
        in
        copy ()));
    print_endline "Conversione completata"
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1
