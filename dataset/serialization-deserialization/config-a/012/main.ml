let sample = {|<catalog>
  <podcast id="p1">
    <title>Conversazioni</title>
    <description>Un podcast di esempio</description>
    <episode id="e1"><title>Prima puntata</title><duration>00:12:30</duration><link>https://example.org/1</link></episode>
    <episode id="e2"><title>Seconda puntata</title><duration>01:05:00</duration></episode>
  </podcast>
</catalog>|}

let () =
  match Podcast_xml.decode sample with
  | Error message -> prerr_endline message; exit 1
  | Ok catalog ->
      match Podcast_xml.encode catalog with
      | Error message -> prerr_endline message; exit 1
      | Ok xml -> print_endline xml
