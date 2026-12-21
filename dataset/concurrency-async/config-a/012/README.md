# Prototipo Playlist

Richiede OCaml 5.x, dune 3.x, Lwt e Mtime. Con opam:

```sh
opam install dune lwt mtime
```

Eseguire l'esempio con:

```sh
dune exec ./main.exe
```

Gli ID devono essere univoci tra il brano corrente e quelli in attesa. Le operazioni e la callback sono eseguite sullo stesso ciclo eventi Lwt.
