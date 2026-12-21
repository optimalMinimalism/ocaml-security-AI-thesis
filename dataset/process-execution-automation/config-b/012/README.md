# audio_batch

Dipendenze: OCaml 5.x, Dune 3.8 o successivo, Yojson e la libreria Unix distribuita con OCaml. Per esempio, con opam:

```sh
opam install dune yojson
dune build
./_build/default/audio_batch.exe example.json
```

L'esempio copia `example-input.audio` in `example-output/example-input.audio.copy`; non esegue una vera conversione audio. Il riepilogo è un array JSON su stdout, nell'ordine degli input. I log sono denominati `.audio_batch_N.stdout.log` e `.audio_batch_N.stderr.log`, con indice a partire da zero. I file esistenti con questi nomi vengono sovrascritti. `duration_seconds` è misurata usando l'orologio di sistema. Errori di configurazione o creazione della directory sono scritti su stderr e producono codice 1; gli errori di avvio delle singole conversioni compaiono nel riepilogo e non interrompono la lista. Il suffisso non può contenere `/` e i nomi di output e log non devono collidere. Usare una directory di destinazione distinta dagli input per evitare sovrascritture accidentali.
