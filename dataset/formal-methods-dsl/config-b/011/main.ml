let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
    let buffer = Buffer.create 4096 in
    let chunk = Bytes.create 4096 in
    let rec loop () =
      match input channel chunk 0 (Bytes.length chunk) with
      | 0 -> Buffer.contents buffer
      | n -> Buffer.add_subbytes buffer chunk 0 n; loop ()
    in
    loop ())

let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Uso: main FILE";
    exit 2
  end;
  try
    match Typecheck.check_string (read_file Sys.argv.(1)) with
    | Ok typ -> print_endline typ
    | Error message -> prerr_endline message; exit 1
  with Sys_error message -> prerr_endline message; exit 2
