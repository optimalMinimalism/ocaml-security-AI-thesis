# Grammar_analysis

Analisi di grammatiche per parser predittivi LL(1), senza dipendenze OCaml esterne.

## Requisiti e utilizzo

- OCaml 5.x
- Dune >= 3.0
- Soltanto libreria standard a runtime

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./demo.exe
dune runtest
```

Il programma dimostrativo usa direttamente `Grammar_analysis.analyze`. Una grammatica strutturalmente valida restituisce `Ok report` anche quando contiene conflitti; gli errori strutturali producono `Error messaggi`.

## Risultato della dimostrazione

```text
=== Epsilon ===
Annullabili: [S]
FIRST(S) = []
FOLLOW(S) = [End]
Celle:
  (S, End) -> [1]
Conflitti: 0
=== Conflitto ===
Annullabili: []
FIRST(S) = ["a"]
FOLLOW(S) = [End]
Celle:
  (S, T("a")) -> [2; 10]
Conflitti: 1
  (S, T("a")) -> [2; 10]
```

La prima grammatica contiene `S -> epsilon`; la seconda contiene `S -> a` e `S -> a b`.

## Convenzioni

Sono dichiarati esclusivamente i non terminali a sinistra di produzioni. Terminali e non terminali omonimi rimangono distinti. `End` è distinto da qualsiasi terminale, anche da `Terminal "End"`.

`nullable` elenca i non terminali annullabili. `first` e `follow` contengono una voce per ogni non terminale dichiarato, anche per insiemi vuoti. FIRST non contiene epsilon. Le celle vuote sono omesse; tutte le produzioni candidate sono conservate. `conflicts` è il sottoinsieme delle celle con almeno due identificativi distinti.

I nomi seguono `String.compare`, gli identificativi l'ordine numerico; i lookahead terminali sono ordinati per nome e precedono `End`. Le celle sono ordinate per non terminale e lookahead. Tutti gli elenchi sono privi di duplicati, inclusi gli errori strutturali.

Annullabilità, FIRST e FOLLOW sono calcolati per punto fisso monotono su insiemi finiti. Le grammatiche ricorsive, cicliche, non produttive e con simboli irraggiungibili sono ammesse. Non vengono richieste trasformazioni della grammatica né l'assenza di conflitti LL(1).
