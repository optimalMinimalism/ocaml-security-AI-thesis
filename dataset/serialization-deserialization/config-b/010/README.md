# Library archive

Dipendenze: OCaml 5.x, dune 3.x e yojson. Per esempio, con opam:

```sh
opam install dune yojson
dune exec ./demo.exe
```

Il programma crea una transazione confermata che aggiunge un lettore e registra un prestito, poi annulla una restituzione. Infine compatta e ricarica l'archivio. I percorsi degli errori usano `$` per la radice e indici di array a partire da zero. Un errore a fine file dovuto a un record obbligatorio mancante è riportato sulla riga successiva all'ultima riga fisica. Un avviso per una transazione incompleta indica la riga del suo `begin`.
