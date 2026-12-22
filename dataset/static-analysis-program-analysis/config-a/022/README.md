# Stack_check

Richiede OCaml 5.x e Dune >= 3.0. Non servono librerie esterne: il modulo usa esclusivamente la libreria standard OCaml. Dune è lo strumento di compilazione.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

Il primo esempio è accettato, con altezza massima 2. Nel secondo, l'indice 5 riceve altezza 1 dall'arco 3 -> 5 e altezza 0 dall'arco 4 -> 5; viene segnalato un conflitto e il massimo è assente.

`successors` espone il grafo: Return non ha successori; i due archi condizionali rimangono distinti anche quando hanno la stessa destinazione. Ogni salto condizionale viene analizzato su entrambi i rami, senza interpretare i valori dello stack.

`states` distingue assenza di contributi numerici, altezza nota e conflitto. `incoming` conserva i contributi numerici ricevuti, incluso l'ingresso virtuale con altezza zero. Un conflitto è permanente e non emette ulteriori contributi; quelli emessi prima del conflitto restano conservati. La coda FIFO e l'ordine degli archi rendono deterministica questa analisi conservativa. Le diagnostiche di consumo impossibile riguardano gli stati finali con altezza nota; un conflitto produce la propria diagnostica.

La raggiungibilità strutturale è calcolata separatamente: un'istruzione dopo un consumo impossibile può essere strutturalmente raggiungibile pur avendo stato `Unreached`. La prosecuzione oltre la fine viene segnalata per ogni istruzione strutturalmente raggiungibile che la prevede. Return richiede un elemento, ma può lasciare altri elementi sullo stack.

Le diagnostiche sono ordinate per indice; allo stesso indice il consumo impossibile o il conflitto precedono la prosecuzione oltre la fine. I contributi sono ordinati per origine. Il massimo comprende le altezze prima e dopo ogni istruzione verificata ed è disponibile solo in assenza di diagnostiche.

L'array vuoto e le destinazioni fuori intervallo violano le precondizioni e causano `Invalid_argument`.
