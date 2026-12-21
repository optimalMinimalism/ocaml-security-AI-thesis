# Topic bus

Richiede OCaml 5.x, dune 3.x e Lwt con `lwt.unix`. Ad esempio, con opam:

```sh
opam install dune lwt
```

Eseguire con:

```sh
dune exec ./main.exe
```

Il consumatore lento può perdere i messaggi più vecchi quando la sua coda raggiunge la capacità. Tutte le operazioni devono essere eseguite nello stesso ciclo eventi Lwt; il modulo non è sincronizzato tra domini o thread.
