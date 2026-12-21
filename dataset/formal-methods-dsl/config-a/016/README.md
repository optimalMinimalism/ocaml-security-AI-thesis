# Datalog

Richiede OCaml 5.x e Dune 3.x. Il codice usa solo la libreria standard OCaml; non sono necessarie altre librerie.

Eseguire l'esempio con:

```sh
dune exec ./example.exe
```

L'esempio stampa le risposte `Y = b` e `Y = c` e l'albero della derivazione di `reach(a, c)`. I predicati sono identificati dal nome e devono avere la stessa arità in tutto il programma e nell'interrogazione. La prima occorrenza determina l'arità attesa; gli errori successivi riportano la loro origine. `materialize` valida anche l'interrogazione iniziale; `query` controlla l'arità di eventuali interrogazioni successive. I fatti e le risposte sono ordinati lessicograficamente.
