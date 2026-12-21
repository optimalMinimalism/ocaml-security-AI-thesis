let copy source destination =
  let input = open_in_bin source in
  Fun.protect ~finally:(fun () -> close_in_noerr input) (fun () ->
    let output_channel = open_out_bin destination in
    Fun.protect ~finally:(fun () -> close_out_noerr output_channel) (fun () ->
      let buffer = Bytes.create 65536 in
      let rec loop () =
        let count = input_bytes input buffer 0 (Bytes.length buffer) in
        if count <> 0 then (
          output output_channel buffer 0 count;
          loop ()
        )
      in
      loop ();
      flush output_channel
    )
  )

let () =
  try
    if Array.length Sys.argv <> 4 || Sys.argv.(1) <> "--copy" then (
      prerr_endline "Uso: demo_converter --copy INPUT OUTPUT";
      exit 2
    );
    copy Sys.argv.(2) Sys.argv.(3);
    Printf.printf "Copiato: %s -> %s\n%!" Sys.argv.(2) Sys.argv.(3);
    prerr_endline "Dimostrazione: copia binaria, nessuna transcodifica."
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 2
