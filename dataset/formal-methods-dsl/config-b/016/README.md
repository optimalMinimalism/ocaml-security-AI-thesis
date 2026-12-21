# Datalog

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne oltre alla libreria standard OCaml.

Eseguire l'esempio dalla radice del progetto:

```sh
dune exec ./example.exe
```

L'esempio stampa le risposte `Node = b` e `Node = c`, seguite dalla spiegazione di `reach(a, c)`. La regola 1 usa `reach(a, b)` e `edge(b, c)`; il primo fatto deriva con la regola 0 da `edge(a, b)`.

La validazione considera fatti, regole e interrogazione nell'ordine indicato. La prima occorrenza di un predicato ne stabilisce l'arità attesa; ogni occorrenza successiva incompatibile produce un errore. Le variabili non sicure e quelle nei fatti sono segnalate una volta per nome e origine. Le premesse delle spiegazioni seguono l'ordine degli atomi nel corpo della regola.
