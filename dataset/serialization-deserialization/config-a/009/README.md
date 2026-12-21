# Layout S-expression

Richiede OCaml 5.x, dune 3.x e sexplib. Installazione con opam:

```sh
opam install dune sexplib
```

Eseguire l'esempio con:

```sh
dune exec ./demo.exe
```

L'esempio legge una disposizione versione 1 con una divisione annidata e stampa la versione 2. I percorsi di errore usano indici dei figli a partire da zero. `encode` solleva `Invalid_argument` se una divisione costruita dal chiamante ha meno di due figli o pesi non positivi.
