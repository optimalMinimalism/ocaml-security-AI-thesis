# Request mux

Dipendenze: OCaml 5.x, dune 3.x, Lwt e lwt.unix (pacchetto opam `lwt`).

Eseguire l'esempio con:

```sh
dune exec ./example.exe
```

Il trasporto simulato consegna la seconda risposta prima della prima; la terza richiesta scade. Tutte le operazioni sul componente devono avvenire nello stesso event loop Lwt. Gli identificatori non vengono riutilizzati; se lo spazio degli interi si esaurisce, `request` solleva `Invalid_argument`.
