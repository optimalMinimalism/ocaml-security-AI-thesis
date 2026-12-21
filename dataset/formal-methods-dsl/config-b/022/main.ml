let read_file path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let buffer = Buffer.create 4096 in
      let bytes = Bytes.create 4096 in
      let rec loop () =
        let count = input channel bytes 0 (Bytes.length bytes) in
        if count > 0 then begin
          Buffer.add_subbytes buffer bytes 0 count;
          loop ()
        end
      in
      loop ();
      Buffer.contents buffer)

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main.exe GRAMMATICA PAROLA";
    exit 2
  end;
  try
    let grammar_text = read_file Sys.argv.(1) in
    let word_text = read_file Sys.argv.(2) in
    match Ll1.run ~grammar_text ~word_text with
    | Ok report -> print_string report
    | Error report -> prerr_string report; exit 1
  with Sys_error message ->
    prerr_endline ("Errore I/O: " ^ message);
    exit 2
