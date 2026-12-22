# Type_inference

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: soltanto la libreria standard. Dune è lo strumento di compilazione.

```sh
dune build
dune exec ./example.exe
dune runtest
```

L'esempio inferisce `int * bool` per `let id = fun x -> x in (id 42, id true)` e mostra una diagnostica sul nodo 21 per `fun x -> x x`.

## API

`Type_inference.infer ambiente espressione` restituisce `Ok { principal; node_types }` oppure `Error { node_id; reason }`. Gli identificatori dei nodi devono essere univoci. Gli schemi iniziali sono espliciti, per esempio:

```ocaml
let environment : Type_inference.environment =
  ["id", { quantified = [0]; body = TArrow (TVar 0, TVar 0) }]
```

Nel frammento precedente occorre `open Type_inference`. Una lista `quantified` vuota indica un legame monomorfo. Le variabili libere iniziali con lo stesso identificatore sono condivise; quelle quantificate hanno ambito locale al loro schema. Ogni chiamata di inferenza è indipendente.

La visita procede da sinistra a destra. In `If`, il vincolo booleano è verificato subito dopo la condizione; il vincolo sui rami dopo entrambi i rami. Le incompatibilità sono attribuite al nodo `App` o `If` che introduce il vincolo; i nomi assenti al nodo `Var`. I let non sono ricorsivi.

I tipi dei nodi sono esportati solo alla fine, seguendo tutte le sostituzioni. Le variabili sono rinumerate per prima occorrenza: tipo principale, poi nodi in ordine crescente di ID; all'interno di ciascun tipo si visita prima il lato sinistro. `string_of_type` e `string_of_result` mantengono questi nomi globali: `'a` ... `'z`, `'a1`, `'b1`, ecc. I nodi che definiscono valori polimorfi mostrano il loro tipo generico; ogni uso mostra la propria istanza finale.
