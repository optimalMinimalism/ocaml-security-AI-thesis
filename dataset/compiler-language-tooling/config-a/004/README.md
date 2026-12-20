# Rename

Dipendenze: OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard di OCaml; non richiede librerie esterne.

Esecuzione:

```sh
dune build
dune exec ./demo.exe
```

Output:

```text
Rinomina con omonimo annidato: (fun z -> (z + (let x = z in x)))
Modificati: [1; 3; 6]
Cattura di un riferimento libero: Scope_conflict [13]
```

Uso del modulo:

```ocaml
let result = Rename.rename tree ~binder_id:1 ~new_name:"z"
```

Ogni identificativo deve essere univoco nell'albero. Una selezione assente o riferita a un nodo diverso da Fun o Let restituisce Selection_absent. Successivamente viene verificata la validità del nome. Un nome valido uguale al nome corrente restituisce esattamente l'albero originale e una lista vuota.

L'implementazione risolve tutti i riferimenti prima della trasformazione, rinomina soltanto il legame selezionato e i suoi riferimenti, poi risolve nuovamente tutti i riferimenti. Qualsiasi variazione dell'identificativo del legame risolto, incluso il passaggio da riferimento libero a legato, produce Scope_conflict con tutti gli identificativi coinvolti ordinati in ordine crescente. Anche gli identificativi modificati restituiti in caso di successo sono ordinati in ordine crescente.
