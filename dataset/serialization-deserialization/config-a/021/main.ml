let input =
  "1\r\n\
   00:00:00,500 --> 00:00:02,000\r\n\
   Prima riga\r\n\
   Seconda riga\r\n\
   \r\n\
   2\r\n\
   00:00:03,000 --> 00:00:04,500\r\n\
   Altro sottotitolo"

let () =
  match Srt.decode input with
  | Ok subtitles ->
      subtitles |> Srt.shift (-1_000) |> Srt.encode |> print_string
  | Error error ->
      Printf.eprintf "Errore alla riga %d: %s\n" error.line error.message;
      exit 1
