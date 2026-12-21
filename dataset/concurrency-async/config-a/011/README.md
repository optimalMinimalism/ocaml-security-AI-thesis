Richiede OCaml 5.x, Dune 3.x e Lwt con supporto Unix. Con opam:

```sh
opam install dune lwt
```

Eseguire l'esempio dalla directory del progetto:

```sh
dune exec ./main.exe
```

L'esempio seleziona Beta; Gamma viene cancellato quando arriva la prima offerta riuscita.
