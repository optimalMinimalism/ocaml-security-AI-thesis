# Esempio Type_alias

Richiede OCaml 5.x e Dune 3.x; il codice usa soltanto la libreria standard di OCaml. Dune è necessario per compilare ed eseguire l'esempio.

```sh
dune exec ./main.exe
```

L'esempio espande `pair<int>` in `(int * int)` e segnala il ciclo `left -> right -> left`. Le diagnostiche delle dichiarazioni sono ordinate per dichiarazione; il ciclo rappresentativo è associato alla prima dichiarazione della componente. La catena di una richiesta ciclica termina all'alias raggiunto, mentre `Cycle` contiene il percorso chiuso rappresentativo della componente.
