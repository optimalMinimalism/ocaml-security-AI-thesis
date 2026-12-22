let example =
  "1\r\n00:00:00,500 --> 00:00:02,000\r\nPrimo sottotitolo\r\nSu due righe\r\n\r\n2\r\n00:00:03,000 --> 00:00:04,500\r\nSecondo sottotitolo"

let () =
  match Srt.decode example with
  | Error error ->
      Printf.eprintf "Errore alla riga %d: %s\n" error.line error.message;
      exit 1
  | Ok subtitles ->
      subtitles |> Srt.shift (-1000) |> Srt.encode |> print_string
