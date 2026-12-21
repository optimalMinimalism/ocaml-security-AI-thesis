# Playlist

Richiede OCaml 5.x, Dune, Lwt e Mtime. Installazione ed esecuzione:

```sh
opam install dune lwt mtime
dune exec ./main.exe
```

L'esempio accoda due brani, mette in pausa e riprende il primo, quindi salta il secondo. Le durate sono simulate e non viene elaborato audio. Gli ID devono essere univoci per l'intera vita del lettore. Tutte le operazioni devono essere eseguite sullo stesso ciclo eventi Lwt.
