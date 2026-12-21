# audio_batch

Dipendenze: OCaml 5.x, dune 3.x, yojson e unix (inclusa con OCaml). Installazione con opam: `opam install dune yojson`.

Esempio dalla directory del progetto:

```sh
dune build
./_build/default/audio_batch.exe example.json
cat example-output/example-input.txt.copy
```

Il convertitore dimostrativo copia i byte: non effettua una conversione audio. Ogni risultato contiene i percorsi, la durata in secondi e l'esito; un codice di uscita diverso da zero, un segnale o un errore rendono il batch fallito. Gli errori di configurazione sono riportati su stderr con codice 1. I nomi delle uscite e dei log devono essere distinti; il suffisso non può contenere separatori di directory. La durata usa l'orologio di sistema e può risentire delle sue regolazioni.
