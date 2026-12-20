# Thermal_cycle

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

Il modulo è puro: `create config recipe` costruisce lo stato; `step stato comando` restituisce `Ok (nuovo_stato, fotografia, eventi)` oppure `Error messaggio`. `snapshot stato` non modifica nulla. Conservare il nuovo stato per il comando successivo. Gli errori sono atomici.

Le sonde configurate costituiscono l'intero insieme delle sonde accettate. Le letture sono marcate con il tick corrente; una lista vuota è valida. Le ragioni di sospensione riguardano soltanto il ciclo attivo; la disponibilità delle sonde rimane osservabile anche in Inactive e Completed. In Completed la fotografia conserva ultima fase, riferimento e contatori, ma non ha sottostato attivo.

Gli eventi di ingresso/uscita dei sottostati usano `None` al confine di una fase. Alla fine di una fase vengono emessi, nell'ordine: completamento della fase, uscita da Holding, ingresso nella nuova Ramp oppure completamento del ciclo. Una modifica delle singole ragioni senza modifica della sospensione complessiva non genera un evento di sospensione/ripresa.

L'esempio eseguibile usa due sonde e due fasi, stampa fotografie ed eventi e verifica con assert: scadenza delle letture, pausa sovrapposta, recupero indipendente delle sonde, mantenimento conservato dopo uscita dalla banda e completamento finale. Non simula hardware né attese reali.
