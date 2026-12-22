let example = {|<?xml version="1.0" encoding="UTF-8"?>
<catalog>
  <podcast id="ocaml-news">
    <title>Notizie OCaml</title>
    <description>Un podcast su OCaml &amp; dintorni</description>
    <episode id="ep-1">
      <title>Introduzione</title>
      <duration>00:12:30</duration>
      <link>https://example.org/episodi/1</link>
    </episode>
    <episode id="ep-2">
      <title>Moduli e interfacce</title>
      <duration>01:05:00</duration>
    </episode>
  </podcast>
</catalog>|}

let report_error message =
  prerr_endline message;
  exit 1

let () =
  match Podcast_xml.decode example with
  | Error message -> report_error message
  | Ok catalog ->
      match Podcast_xml.encode catalog with
      | Error message -> report_error message
      | Ok xml -> print_endline xml
