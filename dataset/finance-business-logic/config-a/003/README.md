# Previsione di cassa

Requisiti: OCaml 5.x e Dune >= 3.0. Il modulo usa soltanto Stdlib; non servono librerie esterne.

Con opam, in uno switch OCaml 5.x:

```sh
opam install dune
 dune exec ./main.exe
```

Tutti gli importi sono centesimi con segno. Le somme intermedie e finali devono essere rappresentabili in int64.

L'esempio copre i giorni 1, 2 e 3. A riceve 1000 centesimi ogni giorno. Il giorno 2 trasferisce 5000 centesimi a B e chiude sotto la propria soglia di 8000. Il giorno 3 raggiunge esattamente la soglia e non genera segnalazioni.

Risultato atteso:

```text
giorno conto iniziale entrate uscite finale (centesimi)
1 A 10000 1000 0 11000
1 B 2000 0 0 2000
2 A 11000 1000 5000 7000
2 B 2000 5000 0 7000
3 A 7000 1000 0 8000
3 B 7000 0 0 7000
consolidati (centesimi)
1 13000
2 14000
3 15000
segnalazioni (centesimi)
2 A saldo=7000 soglia=8000
```

La ricorrenza mantiene come riferimento il proprio primo giorno anche quando precede l'intervallo. Sono contabilizzate soltanto le occorrenze comprese nella previsione. I trasferimenti vengono eseguiti integralmente anche se producono saldi negativi.

Il calcolo visita ogni giorno e verifica i calendari dei flussi, senza materializzare anticipatamente le occorrenze. Con D giorni, C conti, F flussi e T trasferimenti, il tempo è O(C log C + D * (C + F + T)); lo spazio comprende il risultato completo e gli array di lavoro.
