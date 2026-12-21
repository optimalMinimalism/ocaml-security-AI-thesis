# Esempio Constant_fold

Requisiti: OCaml 5.x e Dune 3.0 o successivo. Il codice usa soltanto la libreria standard di OCaml; non servono librerie esterne.

Dalla directory del progetto:

```sh
dune exec ./main.exe
```

L'esempio semplifica `(2 + 3) + (if true then x else 1 / 0)` in `(5 + x)`. Effettua due sostituzioni: la somma costante e il condizionale. La variabile viene conservata. Il ramo contenente la divisione per zero non viene visitato, quindi non produce diagnostiche.

Output:

```text
Input: (2 + 3) + (if true then x else 1 / 0)
AST semplificato: (5 + x)
Intervallo della somma ridotta: [1, 6)
Intervallo del condizionale sostituito: [11, 35)
Sostituzioni: 2
Diagnostiche: 0
```

Gli offset sono iniziali inclusi e finali esclusi. Il nodo che sostituisce un condizionale riceve l'intervallo dell'intero condizionale; i suoi eventuali figli conservano i rispettivi intervalli.

Le operazioni aritmetiche usano direttamente `Int64.add`, `Int64.sub`, `Int64.mul` e `Int64.div`, con la loro semantica di overflow. Una divisione visitata il cui divisore si semplifica a zero viene conservata con i figli semplificati e produce una diagnostica sull'intervallo della divisione. Le diagnostiche sono ordinate secondo la visita dei figli da sinistra a destra, seguita dalla valutazione del loro operatore.
