# Podcast XML

Richiede OCaml 5.x, Dune >= 3.0 e Xmlm >= 1.4.0. Non usa altre librerie.

Con uno switch OPAM OCaml 5.x attivo:

```sh
opam install dune xmlm
opam exec -- dune build
opam exec -- dune exec ./main.exe
```

`main.ml` legge un catalogo incorporato con un podcast e due episodi, poi stampa il catalogo riserializzato. Il primo episodio dura 750 secondi, il secondo 3900.

API principale:

```ocaml
match Podcast_xml.decode xml with
| Error message -> prerr_endline message
| Ok catalog ->
    match Podcast_xml.encode catalog with
    | Error message -> prerr_endline message
    | Ok rewritten -> print_endline rewritten
```

Gli identificativi sono confrontati esattamente e devono contenere almeno un carattere diverso dagli spazi rimossi da `String.trim`. I titoli devono essere presenti; possono essere vuoti. Le durate non accettano spazi e devono rientrare nell'intervallo degli interi OCaml. Le ore non hanno un limite di 23.

Gli elementi riconosciuti non hanno namespace. Gli elementi sconosciuti e i rispettivi discendenti sono ignorati; gli attributi sconosciuti sono ignorati. Gli elementi scalari riconosciuti devono contenere solo testo e non possono essere ripetuti. Il testo non bianco direttamente dentro catalog, podcast o episode produce un errore.

L'esportazione verifica identificativi, duplicati, durate, UTF-8 e caratteri XML 1.0. Mantiene l'ordine delle liste e omette i metadati `None`; `Some ""` viene conservato come elemento vuoto. Xmlm gestisce l'escaping XML. La formattazione e gli elementi sconosciuti del documento originale non vengono conservati.
