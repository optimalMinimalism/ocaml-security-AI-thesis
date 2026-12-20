# Thermal_cycle

Richiede OCaml 5.x e Dune >= 3.0. Librerie necessarie: soltanto la libreria standard OCaml; nessuna dipendenza esterna.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

Il modulo è puro: `create` costruisce uno stato immutabile; `step` restituisce nuovo stato, fotografia ed eventi; `snapshot` osserva senza avanzare il tempo. Conservare il nuovo stato per il comando successivo. In caso di `Error` lo stato precedente resta utilizzabile.

Le sonde abilitate sono esattamente quelle elencate nella configurazione. Ogni aggiornamento registra separatamente valore e tick della sonda. Una lettura è disponibile fino all'età massima inclusa. L'ordine delle ragioni nella fotografia è operatore, poi sonde. Fuori dal ciclo attivo le ragioni sono vuote e gli attuatori spenti.

L'esempio usa due sonde e due fasi. Al tick 3 le letture del tick 0 scadono durante una pausa operatore: la fotografia mostra entrambe le ragioni. Resume rimuove soltanto quella operatore; nuove letture rimuovono quella sonde. Al tick 5 la prima fase torna da Mantenimento a Stabilizzazione, conservando il tick di mantenimento accumulato. La seconda fase parte al tick 7 e il ciclo termina al tick 11.

Gli eventi descrivono le transizioni nell'ordine eseguito. L'ingresso iniziale in Rampa è rappresentato da Phase_started; il passaggio tra fasi emette anche Substate_changed con entrambi gli indici. Il completamento conserva nella fotografia riferimento e contatori dell'ultima fase, con stato Completed. Start dopo il completamento restituisce errore.
