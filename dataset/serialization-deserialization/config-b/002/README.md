# Timetable_csv

Richiede OCaml 5.x, dune >= 3.0 e la libreria `csv` (ocaml-csv). Nessun'altra libreria OCaml è necessaria.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' csv
dune build
dune exec ./demo.exe
```

Il dimostrativo importa due corse con colonne riordinate e una colonna aggiuntiva ignorata. Verifica anche il round trip e stampa:

```csv
trip_id,stop_id,stop_sequence,arrival_time,departure_time
A,"Stazione, ""Nord""",1,,24:55:00
A,Capolinea,2,25:09:00,25:10:00
B,Centro,1,07:59:00,08:00:00
```

Gli orari sono secondi dall'inizio del giorno di servizio: `25:10:00` vale 90600. Arrivo e partenza sono indipendenti; una cella vuota corrisponde a `None`.

Le sequenze sono interi decimali OCaml, anche con segno. Gli identificativi vuoti sono ammessi. Non viene imposta alcuna relazione cronologica fra arrivo e partenza. Gli errori semantici vengono raccolti senza restituire risultati parziali. Se il CSV è sintatticamente danneggiato, la lettura termina al primo errore sintattico perché i record successivi non sono delimitabili in modo affidabile.

I record logici includono l'intestazione: un ritorno a capo dentro una cella quotata non incrementa il numero del record. Un documento vuoto è un errore; la sola intestazione restituisce `Ok []`. L'esportazione usa CRLF e non aggiunge una BOM.
