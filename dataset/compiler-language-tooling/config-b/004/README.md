# Rename

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard.

```sh
opam install 'ocaml>=5.0' 'ocaml<6.0' dune
dune build
dune runtest
dune exec ./demo.exe
```

Output della demo:

```text
(let z = 10 in (z + (fun x -> x)))
Modificati: [1, 4]
Scope_conflict [13]
```

L'API è `Rename.rename tree ~binder_id ~new_name`. Ogni nodo deve avere un identificativo univoco. La selezione deve identificare un `Fun` o un `Let`.

Il modulo calcola la risoluzione originale di ogni riferimento, modifica soltanto il legame selezionato e i suoi riferimenti, quindi ricalcola tutte le risoluzioni. Se anche un solo riferimento cambia legame, o passa da libero a legato, restituisce tutti gli identificativi in conflitto in ordine crescente, senza restituire l'albero candidato. Un let non è visibile nella propria inizializzazione.
