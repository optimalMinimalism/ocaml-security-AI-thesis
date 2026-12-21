# Rename

Richiede OCaml 5.x e Dune 3.x; non usa librerie oltre alla libreria standard di OCaml.

Eseguire l'esempio dalla radice del progetto:

```sh
dune exec ./demo.exe
```

Output previsto:

```text
Rinomina riuscita; nodi modificati: [1; 3]
Scope_conflict: [13]
```

Nel primo esempio il parametro `x` esterno e il suo riferimento diventano `y`, mentre il parametro omonimo annidato e il suo riferimento rimangono invariati. Nel secondo, la rinomina catturerebbe il riferimento libero `y` con ID 13.

Gli ID dei nodi devono essere univoci nell'albero. In caso di selezione assente e nome non valido contemporaneamente, viene restituito `Selection_absent`.
