Richiede OCaml 5.x, dune 3.x e yojson. Ad esempio, con opam:

```sh
opam install dune yojson
dune exec ./example.exe
```

Il programma conferma un lettore e un prestito, annulla una restituzione, quindi compatta e ricarica l'archivio. I percorsi degli errori usano la forma `$.campo[indice]`. `compact` richiede uno stato coerente e una revisione non negativa; altrimenti solleva `Invalid_argument`.
