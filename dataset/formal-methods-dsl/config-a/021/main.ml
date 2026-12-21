let read_file path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let buffer = Buffer.create 4096 in
      let chunk = Bytes.create 4096 in
      let rec read () =
        let count = input channel chunk 0 (Bytes.length chunk) in
        if count > 0 then begin
          Buffer.add_subbytes buffer chunk 0 count;
          read ()
        end
      in
      read ();
      Buffer.contents buffer)

let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline ("Uso: " ^ Sys.argv.(0) ^ " FILE");
    exit 2
  end;
  let path = Sys.argv.(1) in
  try
    match Typecheck.check_string (read_file path) with
    | Ok ty -> print_endline ty
    | Error message ->
        prerr_endline (path ^ ": " ^ message);
        exit 1
  with
  | Sys_error message ->
      prerr_endline ("Errore di lettura: " ^ message);
      exit 2
