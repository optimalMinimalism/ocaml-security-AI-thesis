# Segnalatore RGB

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa esclusivamente la libreria standard OCaml. Dune e il compilatore sono strumenti di compilazione.

Esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

Output atteso:

```text
0 ms: base RGB(0,255,0)
500 ms: allarme RGB(255,0,0)
1499 ms: allarme RGB(255,0,0)
1500 ms: base RGB(0,0,255)
2000 ms: base RGB(0,255,0)
2100 ms: nessuna RGB(0,0,0)
```

A 1500 ms l'allarme scade esattamente. La segnalazione base torna visibile nella fase blu, perche il suo tempo continua a decorrere mentre e nascosta.

Lo stato e immutabile: passare a ogni chiamata di `applica` lo stato restituito dalla chiamata precedente. Le durate sono valori `int64` positivi in millisecondi; i timestamp sono `int64` non decrescenti. Gli input non validi producono `Invalid_argument`.

Le sequenze possono avere un periodo complessivo superiore al massimo intero con segno a 64 bit: il calcolo gestisce anche questo caso senza overflow logici. Una rimozione di chiave assente non modifica le attivazioni, salvo la normale eliminazione delle segnalazioni scadute al timestamp dell'evento.
