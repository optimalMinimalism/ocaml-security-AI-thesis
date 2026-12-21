# Petri

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: il modulo usa esclusivamente la libreria standard.

Con OCaml e opam già configurati:

```sh
opam install 'dune>=3.0'
dune exec ./main.exe
```

L'esempio in main.ml stampa:

```text
Nodo 0 (profondità 0): pending=1, done=0
Nodo 1 (profondità 1): pending=0, done=1
0 --finish--> 1
Nodi senza mosse: [1]
Cammino: Some [finish]
```

`Petri.parse source` costruisce una rete astratta. `Petri.explore net ~max_depth ~target` restituisce nodi in ordine di scoperta BFS, archi nell'ordine di visita dei nodi e di dichiarazione delle transizioni, identificatori dei nodi senza mosse e un cammino minimo opzionale. Le marcature elencano i posti nell'ordine di dichiarazione. Un obiettivo iniziale produce `Some []`.

I nomi delle dichiarazioni devono essere globalmente univoci, anche tra posti e transizioni. Le parole della grammatica possono essere usate come nomi nei contesti in cui è atteso un identificatore. Le mappe di consumo e produzione sono controllate separatamente: un posto può comparire una volta in ciascuna. Sono accettate mappe vuote; non sono ammessi commenti o virgole finali.

Le quantità devono essere rappresentabili come OCaml `int`; un intero non rappresentabile produce `Syntax_error`. Gli errori restituiscono una variante strutturata `kind`, un messaggio e un offset in byte a partire da zero per gli errori nel sorgente. Gli errori dei parametri di esplorazione hanno `offset = None`.

Alla profondità massima vengono ancora controllate tutte le transizioni per individuare i nodi senza mosse, ma non vengono emessi archi uscenti. Una transizione senza effetti è una mossa abilitata e può generare un cappio, se il nodo è sotto il limite di profondità. L'esplorazione può richiedere memoria proporzionale al numero di marcature e archi raggiungibili entro il limite.
