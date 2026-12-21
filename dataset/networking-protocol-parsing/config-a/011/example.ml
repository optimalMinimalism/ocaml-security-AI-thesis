(* Run with: dune exec ./example.exe *)
let () =
  let line = "@time=2024-01-01T12:00:00Z;flag :alice!u@host PRIVMSG #ocaml :Hello, IRC!\r\n" in
  match Irc_line.parse line with
  | Error { position; description } ->
      Printf.eprintf "Error at byte %d: %s\n" position description
  | Ok message ->
      List.iter
        (fun (key, value) ->
          match value with
          | None -> Printf.printf "tag %s (no value)\n" key
          | Some value -> Printf.printf "tag %s=%S\n" key value)
        message.tags;
      Option.iter (Printf.printf "prefix: %s\n") message.prefix;
      (match message.command with
       | Irc_line.Named name -> Printf.printf "command: %s\n" name
       | Irc_line.Numeric number -> Printf.printf "command: %03d\n" number);
      List.iter (Printf.printf "parameter: %S\n") message.params
