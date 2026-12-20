# Grammar_analysis

Richiede OCaml 5.x e dune >= 3.0. Il codice usa esclusivamente la libreria standard; dune serve per la compilazione.

Esecuzione:

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./demo.exe
```

Il modulo espone `Grammar_analysis.analyze grammar`. Restituisce `Ok report` anche in presenza di conflitti LL(1), oppure `Error errors` per errori strutturali. Le celle vuote sono omesse. `Terminal "End"` è distinto dal marcatore `End`; analogamente `T "A"` e `N "A"` appartengono a categorie distinte.

La dimostrazione analizza:

```text
1: S -> A a
2: S -> a
3: A -> epsilon
```

Risultato:

```text
Annullabili: {"A"}
FIRST("A") = {}
FIRST("S") = {"a"}
FOLLOW("A") = {Terminal("a")}
FOLLOW("S") = {End}
Celle:
  ("A", Terminal("a")) -> {3}
  ("S", Terminal("a")) -> {1, 2}
Conflitti:
  ("S", Terminal("a")) -> {1, 2}
LL(1): false
```

La produzione epsilon di A viene selezionata tramite FOLLOW(A). Le due produzioni di S condividono il lookahead `a`, quindi entrambe restano nella cella in conflitto.

Annullabilità, FIRST e FOLLOW crescono monotonicamente fino al punto fisso su insiemi finiti. Questo garantisce la terminazione anche con ricorsione e cicli. Ogni analisi usa stato locale, senza stato globale condiviso.
