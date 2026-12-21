# Lettore TFTP

Richiede OCaml 5.x e Dune 3.x. Il codice usa soltanto la libreria standard OCaml; non sono necessarie librerie esterne.

Eseguire l'esempio dalla radice del progetto:

```sh
dune exec ./example.exe
```

Gli offset degli errori sono indicizzati da zero; per un byte mancante l'offset coincide con la lunghezza del datagramma. Le stringhe OCaml sono usate come sequenze di byte, anche per il contenuto DATA.
