# Tournament_json

Dipendenze: OCaml 5.x, Dune 3.x e Yojson. Ad esempio, con opam:

```sh
opam install dune yojson
```

Eseguire l'esempio:

```sh
dune exec ./example.exe
```

L'output è un torneo in versione 2 con l'identificatore `p1`; `null` e `0` rimangono distinti. I percorsi degli errori usano `$` per la radice e indici degli array a partire da zero.
