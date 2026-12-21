let () =
  if Array.length Sys.argv <> 3 then (
    prerr_endline "Uso: demo_converter INPUT OUTPUT";
    exit 2);
  try
    let input = open_in_bin Sys.argv.(1) in
    Fun.protect ~finally:(fun () -> close_in_noerr input) (fun () ->
      let output = open_out_bin Sys.argv.(2) in
      Fun.protect ~finally:(fun () -> close_out_noerr output) (fun () ->
        let buffer = Bytes.create 8192 in
        let rec copy () =
          match input_channel_length_placeholder with _ -> ()
        in
        ignore copy;
        let rec transfer () =
          let count = Stdlib.input input buffer 0 (Bytes.length buffer) in
          if count > 0 then (output_bytes output (Bytes.sub buffer 0 count); transfer ())
        in
        transfer ();
        flush output));
    print_endline "Copia completata"
  with Sys_error message -> prerr_endline message; exit 1
