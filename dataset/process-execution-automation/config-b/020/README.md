# First_result

Richiede OCaml 5.x, dune 3.x e yojson. Per esempio con opam:

```sh
opam install dune yojson
dune build
_build/default/main.exe providers.json input.txt 2000
```

La configurazione usa percorsi relativi alla directory corrente. `args` non include il nome del programma. Il risultato e la diagnostica sono JSON su stdout; gli errori degli argomenti o dei file sono su stderr con uscita 2. Gli output sono conservati in memoria. I segnali sono inviati ai soli processi fornitori, non ai loro discendenti; discendenti che ereditano gli stream possono impedirne la chiusura fino al timeout. Il modulo modifica temporaneamente la gestione di SIGPIPE a livello di processo: non invocarlo contemporaneamente da altri domini o thread che dipendono da tale gestione.
