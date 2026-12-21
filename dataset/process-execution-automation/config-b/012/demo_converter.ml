let () =
  if Array.length Sys.argv <> 3 then (
    prerr_endline "uso: demo_converter INPUT OUTPUT";
    exit 2
  );
  try
    let ic = open_in_bin Sys.argv.(1) in
    Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
      let oc = open_out_bin Sys.argv.(2) in
      Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () ->
        let buffer = Bytes.create 8192 in
        let rec copy () =
          let count = input ic buffer 0 (Bytes.length buffer) in
          if count > 0 then (
            output oc buffer 0 count;
            copy ()
          )
        in
        copy ();
        flush oc));
    Printf.printf "Copiato %s in %s\n" Sys.argv.(1) Sys.argv.(2)
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1
