# Power_controller

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: viene usata soltanto la libreria standard. Dune è lo strumento di compilazione.

Esecuzione dell'esempio:

```sh
dune exec ./example.exe
```

L'esempio stampa la qualificazione iniziale, l'alimentazione esterna con ricarica, la perdita della sorgente, l'intervallo di trasferimento, il funzionamento a batteria, la disabilitazione dei secondari, la nuova qualificazione esterna, il trasferimento di ritorno e lo spegnimento.

`create` distingue `Ok controller` da `Error errors`. `step controller event` restituisce una nuova istanza e le uscite relative all'evento; non modifica l'istanza precedente. `snapshot` restituisce le uscite correnti con una lista delle transizioni vuota. Le transizioni di `step` includono solo cambiamenti di stato pubblico avvenuti durante quell'evento, ordinati temporalmente.

Ogni evento porta un campione valido e aggiorna la memoria dei carichi secondari. Start inizializza tale memoria soltanto quando accende da Off; negli altri stati il comando Start è ignorato, mentre il campione viene elaborato normalmente. Stop prevale sulle scadenze, elimina tutte le fasi temporizzate e disattiva le uscite. Un successivo Start inizializza nuovamente la memoria dei secondari.

I temporizzatori partono dai campioni osservati: non si ricostruiscono cambiamenti tra due eventi e non si retrodatano transizioni. Quando un evento completa una fase, l'eventuale fase successiva inizia all'istante di quell'evento. In particolare, entrando in Battery con sorgente esterna presente, la nuova qualificazione parte da quell'istante. Durante un trasferimento annullato verso l'esterno si attende comunque la scadenza originale; alla scadenza si seleziona Battery soltanto se disponibile. Una ricomparsa dell'esterno può avviare una nuova qualificazione dopo tale ingresso in Battery.

Le percentuali devono essere finite e comprese fra 0 e 100. Gli istanti possono essere negativi ma devono essere non decrescenti; gli intervalli sono gestiti anche quando la differenza matematica supera Int64.max_int. Gli input di evento non validi sollevano Invalid_argument senza modificare il controllore.
