# Catalogo podcast XML

Richiede OCaml 5.x, Dune >= 3.8 e Xmlm >= 1.4.0. Non usa altre librerie.

```sh
opam install . --deps-only
dune build
dune exec ./main.exe
```

`main.ml` legge un podcast con due episodi, lo riscrive in XML e verifica il round-trip.

API:

```ocaml
match Podcast_xml.decode xml with
| Error message -> prerr_endline message
| Ok catalog ->
    match Podcast_xml.encode catalog with
    | Error message -> prerr_endline message
    | Ok output -> print_endline output
```

`duration` contiene secondi interi non negativi. Le durate XML richiedono almeno due cifre per le ore e precisamente due per minuti e secondi. I valori che eccedono `max_int` producono un errore.

Gli identificativi sono confrontati esattamente, distinguendo maiuscole e minuscole. Un attributo `id` presente ma vuoto è ammesso; la sua unicità resta obbligatoria. Analogamente, un titolo presente ma vuoto è ammesso. `None` omette il relativo elemento; `Some ""` produce un elemento vuoto.

Gli elementi sconosciuti vengono ignorati con tutto il loro sottoalbero. I nomi del formato non hanno namespace. Gli elementi testuali riconosciuti non ammettono elementi figli. Nei contenitori è ammesso soltanto testo costituito da spazi XML. Gli elementi singoli ripetuti producono un errore.

La serializzazione preserva l'ordine dei podcast e degli episodi, non la formattazione originale, i commenti o gli elementi sconosciuti. Prima della scrittura vengono verificati identificativi duplicati, durate negative e validità UTF-8/XML 1.0 delle stringhe.
