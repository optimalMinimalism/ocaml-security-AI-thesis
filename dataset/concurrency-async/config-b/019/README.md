# Request_mux

Dipendenze: OCaml 5.x, dune >= 3.8, Lwt con lwt.unix (pacchetto opam `lwt`).

```sh
opam install dune lwt
dune exec ./example.exe
```

L'esempio stampa prima la risposta alla seconda richiesta, poi quella alla prima e infine il timeout della terza. Il componente è destinato a un solo event loop Lwt: non chiamare le sue funzioni simultaneamente da domini o thread diversi. La chiusura e il timeout non cancellano l'operazione di invio sottostante; gli eventuali risultati tardivi vengono ignorati.
