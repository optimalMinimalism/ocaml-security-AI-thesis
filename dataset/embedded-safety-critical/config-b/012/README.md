# Monitor energia

Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie esterne: viene usata soltanto la libreria standard OCaml.

Esecuzione:

```sh
dune exec ./esempio.exe
```

L'esempio integra un attraversamento dello zero, esclude un intervallo troppo lungo e chiude due periodi. Il primo periodo riporta 25 Wh assorbiti, 25 Wh restituiti, 3600000 ms integrati e 7200000 ms esclusi. Il secondo riporta 50 Wh assorbiti e 3600000 ms integrati.

Le energie utilizzano la normale aritmetica `float` IEEE 754: arrotondamenti e overflow a infinito sono possibili per valori estremi. Un intervallo o una somma di durate non rappresentabile in `int64` causa `Invalid_argument`.
