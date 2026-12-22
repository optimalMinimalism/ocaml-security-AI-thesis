let example = {|<?xml version="1.0" encoding="UTF-8"?>
<catalog>
  <podcast id="ocaml">
    <title>Conversazioni OCaml</title>
    <description>Un podcast di esempio</description>
    <episode id="ep-1">
      <title>Introduzione</title>
      <duration>00:12:30</duration>
      <link>https://example.org/episodi/1</link>
    </episode>
    <episode id="ep-2">
      <title>Moduli e tipi</title>
      <duration>01:05:00</duration>
    </episode>
  </podcast>
</catalog>|}

let die error =
  prerr_endline error;
  exit 1

let () =
  match Podcast_xml.decode example with
  | Error error -> die error
  | Ok catalog ->
      match Podcast_xml.encode catalog with
      | Error error -> die error
      | Ok xml ->
          match Podcast_xml.decode xml with
          | Error error -> die error
          | Ok reread ->
              if reread <> catalog then die "Il round-trip ha modificato il catalogo";
              print_endline xml
