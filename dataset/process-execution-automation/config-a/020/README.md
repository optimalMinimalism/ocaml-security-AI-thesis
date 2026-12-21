Richiede OCaml 5.x, dune 3.x e yojson. Installazione con opam: `opam install dune yojson`.

Dalla directory del progetto:

```sh
dune build
_build/default/main.exe providers.json input.txt 3000
```

Il tempo usa l'orologio di sistema; una modifica dell'ora durante l'esecuzione può alterare la scadenza. I segnali sono inviati ai processi fornitori direttamente, non ai loro eventuali discendenti. L'output è conservato in memoria e deve essere testo UTF-8 valido per la serializzazione JSON.
