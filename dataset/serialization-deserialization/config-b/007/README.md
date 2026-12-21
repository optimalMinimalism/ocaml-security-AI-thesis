# Timetable CSV

Richiede OCaml 5.x, dune e la libreria `csv` (pacchetti opam `dune` e `csv`).

```sh
opam install dune csv
dune exec ./demo.exe
```

La demo importa due corse, una cella di arrivo vuota e l'orario `25:10:00`, quindi stampa il CSV esportato. I record sono numerati da 1, contando l'intestazione come primo record logico. Le righe con un numero di campi diverso dall'intestazione sono considerate errate; le colonne aggiuntive dichiarate nell'intestazione sono ignorate. Gli identificativi vuoti e le sequenze intere negative sono ammessi. Una corsa senza fermate non ha rappresentazione nel CSV e non viene conservata in un round trip.
