# Constant_fold

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: viene usata soltanto la libreria standard.

Esecuzione:

```sh
dune exec ./main.exe
```

L'esempio semplifica `((2 + 3) + x) + (if false then 1 / 0 else 7)` in `((5 + x) + 7)`, con due sostituzioni e nessuna diagnostica. Verifica inoltre che la stessa divisione, visitata separatamente, produca una diagnostica.

I tipi pubblici sono definiti in `constant_fold.mli`. `Constant_fold.fold` restituisce `{ ast; replacements; diagnostics }`. Gli intervalli sono offset iniziali inclusi e finali esclusi. La diagnostica di divisione per zero usa l'intervallo dell'intero nodo di divisione, anche quando il numeratore non è costante. Gli overflow seguono direttamente la semantica di `Int64`.
