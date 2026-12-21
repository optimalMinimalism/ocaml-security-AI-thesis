let input =
  "1\n00:00:01,000 --> 00:00:02,500\nPrima riga\nSeconda riga\n\n\
   2\n00:00:03,000 --> 00:00:04,000\nUn altro sottotitolo\n"

let () =
  match Srt.decode input with
  | Error e -> Printf.eprintf "Riga %d: %s\n" e.line e.message
  | Ok subtitles -> print_string (Srt.encode (Srt.shift (-1500) subtitles))
