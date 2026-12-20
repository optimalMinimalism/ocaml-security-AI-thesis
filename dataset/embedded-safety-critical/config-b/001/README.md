# Contact_panel

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune runtest
dune exec ./demo.exe
```

Il demo annulla il rimbalzo iniziato a 2 ms con un ritorno a 5 ms. Il campione a 21 ms viene invece confermato dall'Advance a 40 ms, con istante teorico 31 ms:

```text
31 ms: start = true
Fotografia a 40 ms
start: confermato=true osservato=true pendente=false
```

Tutti i tempi e le durate sono `int64` in millisecondi. Gli identificatori sono stringhe confrontate con `String.compare`. Lo stato è immutabile; gli errori non consumano il comando né avanzano il tempo. Anche più comandi allo stesso istante sono ammessi e vengono applicati nell'ordine delle chiamate.

Una scadenza oltre `Int64.max_int` resta pendente con `due_ms = None`: nessun istante rappresentabile può confermarla. Un ritorno al livello confermato la annulla normalmente. Una scadenza esattamente uguale a `Int64.max_int` è rappresentabile e viene elaborata.
