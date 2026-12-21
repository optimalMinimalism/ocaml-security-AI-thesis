let read_file path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let buffer = Buffer.create 4096 in
      let chunk = Bytes.create 4096 in
      let rec loop () =
        match input channel chunk 0 (Bytes.length chunk) with
        | 0 -> Buffer.contents buffer
        | count -> Buffer.add_subbytes buffer chunk 0 count; loop ()
      in
      loop ())

let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Uso: main.exe PERCORSO";
    exit 2
  end;
  try
    let source = read_file Sys.argv.(1) in
    match Typed_dsl.Typecheck.check_string source with
    | Ok ty -> print_endline ty
    | Error message -> prerr_endline message; exit 1
  with
  | Sys_error message ->
      prerr_endline ("Errore di I/O: " ^ message);
      exit 2
