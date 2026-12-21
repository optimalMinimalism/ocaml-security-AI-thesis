Richiede OCaml 5.x e Dune 3.x. Non sono necessarie librerie oltre a Stdlib.

Eseguire `dune exec ./main.exe`.

Output atteso:

```text
Abbonamento: cliente-1
Base: giorni 1-10 (10), imponibile 1000, IVA 220, totale 1220 centesimi
Plus: giorni 11-20 (10), imponibile 2000, IVA 440, totale 2440 centesimi
Totali: imponibile 3000, IVA 660, da pagare 3660 centesimi
```

Il servizio è sospeso dal giorno 21 al giorno 30.
