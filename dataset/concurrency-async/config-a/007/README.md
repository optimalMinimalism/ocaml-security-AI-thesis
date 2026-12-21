# Sensor debounce

Dipendenze: OCaml 5.x, Dune 3.x e Lwt con `lwt.unix`.

```sh
opam install dune lwt
dune exec ./main.exe
```

L'esempio invia aggiornamenti ravvicinati per due sensori e chiude lo stream. Gli aggiornamenti in attesa alla chiusura vengono emessi immediatamente. L'ordine delle emissioni tra sensori diversi non è garantito.
