let sample =
  "1\n00:00:01,000 --> 00:00:03,000\nPrima riga\nSeconda riga\n\n\
   2\n00:00:04,000 --> 00:00:06,000\nUn altro sottotitolo\n"

let () =
  match Srt.decode sample with
  | Error error ->
      Printf.eprintf "Errore alla riga %d: %s\n" error.line error.message;
      exit 1
  | Ok subtitles ->
      subtitles |> Srt.shift (-1500) |> Srt.encode |> print_string
