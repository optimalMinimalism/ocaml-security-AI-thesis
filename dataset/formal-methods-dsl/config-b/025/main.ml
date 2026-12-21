let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel)
    (fun () -> really_input_string channel (in_channel_length channel))

let () =
  let widening_delay = ref 0 in
  let narrowing_steps = ref 2 in
  let input = ref None in
  let options = [
    "--widening-delay", Arg.Set_int widening_delay,
      "N applicazioni iniziali senza widening";
    "--narrowing-steps", Arg.Set_int narrowing_steps,
      "N massimo di applicazioni di narrowing"
  ] in
  let usage = "main.exe [opzioni] programma.dsl" in
  let positional path =
    match !input with
    | None -> input := Some path
    | Some _ -> raise (Arg.Bad "specificare un solo file") in
  Arg.parse options positional usage;
  match !input with
  | None -> Arg.usage options usage; exit 2
  | Some path ->
      try
        let source = read_file path in
        match Analyzer.analyze ~widening_delay:!widening_delay
                ~narrowing_steps:!narrowing_steps source with
        | Ok json -> print_endline (Yojson.Basic.pretty_to_string json)
        | Error message -> prerr_endline message; exit 1
      with Sys_error message -> prerr_endline message; exit 1
