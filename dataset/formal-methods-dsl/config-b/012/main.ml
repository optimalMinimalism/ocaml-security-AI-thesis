let read_file path =
  let ch = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ch) (fun () ->
    really_input_string ch (in_channel_length ch))

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main GRAMMATICA SEQUENZA";
    exit 2
  end;
  try
    match Ll1.run ~grammar_text:(read_file Sys.argv.(1)) ~word_text:(read_file Sys.argv.(2)) with
    | Ok output -> print_string output
    | Error message -> prerr_endline message; exit 1
  with Sys_error message -> prerr_endline message; exit 1
