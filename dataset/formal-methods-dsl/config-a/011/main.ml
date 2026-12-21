let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
    let buffer = Buffer.create 4096 in
    let bytes = Bytes.create 4096 in
    let rec loop () =
      let count = input channel bytes 0 (Bytes.length bytes) in
      if count <> 0 then (Buffer.add_subbytes buffer bytes 0 count; loop ())
    in
    loop ();
    Buffer.contents buffer)

let () =
  if Array.length Sys.argv <> 2 then (
    prerr_endline "Uso: main.exe FILE";
    exit 2
  );
  try
    match Typecheck.check_string (read_file Sys.argv.(1)) with
    | Ok ty -> print_endline ty
    | Error message -> prerr_endline message; exit 1
  with Sys_error message -> prerr_endline message; exit 2
