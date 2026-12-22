# Definite assignment

Richiede OCaml 5.x e Dune >= 3.0. L'unica libreria necessaria è la libreria standard OCaml, con Set e Map; non servono pacchetti OCaml aggiuntivi. Dune è lo strumento di compilazione.

Esecuzione:

```sh
dune exec ./example.exe
```

Output:

```text
Raggiungibili: {body, entry, exit, left, merge, right}
body: IN={x} OUT={x}
entry: IN={x} OUT={x}
exit: IN={x} OUT={x}
left: IN={x} OUT={x, y}
merge: IN={x} OUT={x}
right: IN={x} OUT={x}
Diagnostiche:
exit:0: y non certamente assegnata
merge:0: y non certamente assegnata
```

L'esempio assegna y soltanto nel ramo left. Il ciclo merge -> body -> merge non rende y certamente assegnata. Le due letture di y nella stessa Print producono una sola diagnostica. La lettura nel Return è inclusa, mentre il blocco unreachable è escluso.

Gli insiemi sono inizializzati all'insieme di tutte le variabili dichiarate. Ogni iterazione interseca le uscite dei predecessori raggiungibili e aggiunge le destinazioni degli assegnamenti per ottenere l'uscita. Per l'ingresso viene sempre intersecato anche il contributo esterno initially_initialized, inclusi i casi con archi di ritorno all'ingresso. La successione discendente su insiemi finiti termina al massimo punto fisso dell'analisi must.

Dopo la convergenza, una seconda scansione controlla le letture nell'ordine delle istruzioni, prima di aggiungere la destinazione di ciascun assegnamento. Entrambi i successori di ogni Branch sono considerati possibili. Le diagnostiche sono ordinate lessicograficamente per blocco, poi numericamente per posizione, poi lessicograficamente per variabile.
