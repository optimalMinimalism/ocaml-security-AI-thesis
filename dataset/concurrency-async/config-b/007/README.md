# Sensor debounce

Richiede OCaml 5.x, Dune 3.x e Lwt con `lwt.unix`.

```sh
opam install dune lwt
dune exec ./main.exe
```

L'esempio invia aggiornamenti ravvicinati per due sensori e chiude lo stream. L'ordine delle emissioni può variare.
