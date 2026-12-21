Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

Esecuzione:

```sh
dune exec ./main.exe -- example.rw 10
```

Output:

```text
0: add(zero,succ(zero))
1: rule=0 position=[] -> succ(zero)
Finale: succ(zero)
Arresto: Normal_form
```

Usare `-` come percorso per leggere da standard input. Il limite è il numero massimo di riscritture registrate.

Il DSL richiede prima tutte le dichiarazioni `symbol nome/arita;`, poi le regole, infine una sola direttiva `start`. Sono ammessi spazi, tabulazioni e ritorni a capo tra i token. Gli offset degli errori testuali sono indici di byte a partire da zero. Gli interi devono essere rappresentabili dal tipo `int` di OCaml. Le applicazioni con lista vuota, come `zero()`, sono accettate per simboli di arità zero.

L'interfaccia espone `parse` e `run`; `program` è astratto e può essere costruito tramite `parse`. Ogni passo riporta l'indice della regola, la posizione nel termine prima della riscrittura e l'intero termine risultante. `Cycle i` identifica l'occorrenza precedente nella sequenza che comprende l'iniziale all'indice zero. `Step_limit` viene restituito soltanto se esiste ancora una riscrittura e il limite ne impedisce l'esecuzione; un ciclo ha precedenza e una forma normale raggiunta esattamente al limite produce `Normal_form`.
