# Stack_check

## Dipendenze ed esecuzione

- OCaml 5.x.
- Dune >= 3.0, soltanto come sistema di compilazione.
- Unica libreria utilizzata: libreria standard OCaml. Nessun pacchetto esterno.

Eseguire:

```sh
dune build
dune exec ./main.exe
```

Il primo esempio viene accettato con altezza massima 2. Il secondo segnala una confluenza all'indice 6, con altezza 1 dall'arco 3 -> 6 e altezza 2 dall'arco 5 -> 6.

## Semantica del risultato

Gli archi conservano la distinzione fra prosecuzione sequenziale, salto incondizionato e i due esiti del salto condizionato. `Return` non ha successori e puo lasciare elementi residui. Non viene effettuata alcuna analisi dei valori: entrambi gli esiti di un condizionale sono considerati possibili.

La raggiungibilita strutturale viene calcolata separatamente, anche oltre istruzioni con underflow o conflitto. Una prosecuzione oltre l'array viene segnalata se la relativa istruzione e strutturalmente raggiungibile, anche quando manca un'altezza numerica verificabile.

La propagazione numerica usa una coda FIFO, visitando prima l'esito preso dei condizionali. Gli stati evolvono soltanto da `Unreached` a `Known`, eventualmente a `Conflict`. Il conflitto e assorbente: non emette altre altezze. I contributi gia trasmessi prima della scoperta del conflitto non vengono ritirati; tutti quelli successivamente ricevuti vengono comunque conservati. Ogni istruzione emette al massimo una volta, quindi anche i cicli con variazione dell'altezza terminano nell'analisi.

`Unreached` indica assenza di contributi numerici: per sapere se un indice e strutturalmente irraggiungibile bisogna consultare `unreachable`. Un'altezza `Known` e l'altezza in ingresso, anche se il consumo dell'istruzione e impossibile. Dopo un consumo impossibile non viene propagato alcun contributo uscente. Gli underflow vengono ricavati dalle altezze effettivamente ricevute, anche nei nodi in conflitto, eliminando duplicati della stessa altezza.

Le diagnostiche sono ordinate per indice; a parita di indice: underflow, conflitto, prosecuzione fuori intervallo. I contributi identificano gli archi entranti, oppure l'ingresso iniziale di altezza zero. Il massimo comprende lo stack iniziale e le altezze prima e dopo ciascuna istruzione verificata; e assente in presenza di qualunque diagnostica.

Come previsto dal contratto, l'array deve essere non vuoto e le destinazioni interne all'array; violazioni generano `Invalid_argument`.
