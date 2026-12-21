# Process_lines

Richiede OCaml 5.x, dune e Lwt (`lwt.unix`). Non viene usata una shell per avviare il processo; `args` esclude `argv[0]`.

## Compilazione ed esempio

In un ambiente opam con OCaml 5.x:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec ./main.exe -- _build/default/helper.exe
```

Un possibile output è:

```text
stderr[1] = "avviso"
stderr[2] = "fine"
stdout[1] = "prima"
stdout[2] = ""
stdout[3] = "ultima"
Riepilogo: WEXITED 0; stdout=3; stderr=2
```

L'interleaving tra canali può variare; l'ordine interno di ciascun canale è conservato. L'esempio ritarda asincronamente ogni callback stdout per mostrare l'indipendenza di stderr.

Ogni lettore attende la propria callback prima di proseguire, applicando backpressure soltanto al proprio canale e senza accumulare una coda illimitata di righe. Le callback devono essere cooperative e terminare normalmente. Il riepilogo arriva soltanto dopo EOF su entrambi i canali, completamento delle callback e terminazione del processo.
