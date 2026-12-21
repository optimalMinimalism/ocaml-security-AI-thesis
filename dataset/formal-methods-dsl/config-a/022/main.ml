let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
    really_input_string channel (in_channel_length channel))

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main.exe grammatica.txt parola.txt";
    exit 2
  end;
  try
    let grammar_text = read_file Sys.argv.(1) in
    let word_text = read_file Sys.argv.(2) in
    match Ll1.run ~grammar_text ~word_text with
    | Ok output -> print_string output
    | Error message -> prerr_endline message; exit 1
  with Sys_error message -> prerr_endline message; exit 2
