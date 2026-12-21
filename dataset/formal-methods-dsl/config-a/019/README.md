# Resolver

Richiede OCaml 5.x e Dune 3.x. L'unica libreria OCaml usata è la libreria standard.

Eseguire l'esempio dalla radice del progetto:

```sh
dune exec ./example.exe
```

Output previsto:

```text
Imported symbol: 0; local symbol: 3; local reference: 3
Node 46: ambiguous x (Library, Other)
```

Gli identificatori dei nodi devono essere distinti nell'intero input. Il grafo conserva tutte le importazioni dichiarate, anche quelle verso moduli inesistenti; le componenti fortemente connesse comprendono soltanto i moduli dichiarati. Le componenti sono restituite nell'ordine di completamento dell'algoritmo di Tarjan, con i membri nell'ordine dell'input. `cyclic` indica una componente con più moduli o almeno un autoanello; `self_loops` elenca i moduli della componente con un autoanello. I cicli non sono errori.
