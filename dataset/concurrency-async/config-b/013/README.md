# Topic bus

Dipendenze: OCaml 5.x, dune >= 3.8 e Lwt con `lwt.unix`. Con opam:

```sh
opam install dune lwt
```

Esecuzione:

```sh
dune exec ./main.exe
```

L'esempio pubblica sullo stesso argomento per due consumatori. Quello lento può perdere i messaggi più vecchi quando la sua coda, di capacità 2, è piena. Le operazioni del bus devono essere eseguite nello stesso ciclo eventi Lwt.
