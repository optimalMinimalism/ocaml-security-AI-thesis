# Quiz_tournament

Dipendenze: OCaml 5.x, dune >= 3.10 e lwt >= 5.7. Il pacchetto opam lwt fornisce anche la libreria lwt.unix.

Installazione ed esempio:

```sh
opam install . --deps-only
dune exec ./demo.exe
```

Output:

```text
Ada: 1 punti
Bruno: 1 punti
Vincitore: Ada
```

Il turno ordinario termina con entrambe le risposte corrette. Nello spareggio risponde soltanto Ada; dopo 0,1 secondi il timer conclude il torneo. Lo spareggio non aggiunge punti.

Usare tutte le funzioni sul medesimo event loop Lwt, senza chiamate concorrenti da altri domini o thread. I comandi sono sincroni e atomici; interfacce asincrone possono invocarli dalle proprie callback. Gli eventi sono risolti nell'ordine effettivo di elaborazione, senza confrontare la risposta con l'orologio: se il timer è già pronto ma la risposta viene elaborata prima, la risposta può essere accettata.

Gli identificatori dei turni sono progressivi e distinti all'interno del torneo. Ogni callback del timer verifica il proprio identificatore prima di modificare lo stato. I timer superati restano innocui fino alla loro naturale scadenza.

Gli snapshot contengono valori immutabili, tutti i giocatori con il loro stato di attività e soltanto i dati pubblici della domanda corrente. deadline_unix è una scadenza indicativa per l'interfaccia; la chiusura è governata da Lwt_unix.sleep. Non sono pubblicate le opzioni scelte dai giocatori.

La classifica finale include soltanto giocatori attivi, ordinati per punti decrescenti e identificatore crescente. I ritirati conservano i punti negli snapshot. Il ritiro in Lobby non conclude il torneo; dopo l'avvio, zero o un giocatore attivo provocano la conclusione immediata. Nello spareggio si applica anche la conclusione immediata quando rimangono zero o un candidato, indipendentemente dagli altri giocatori attivi.

La validazione delle risposte segue questo ordine: torneo concluso, assenza di turno, identificatore del turno, ammissibilità, validità dell'opzione, duplicazione. Un indice inesistente restituisce Invalid_option senza registrare la risposta. Una risposta accettata può chiudere il turno e aprire il successivo prima che il comando restituisca Answer_accepted.

await_finished può essere chiamata prima o dopo la conclusione e da più chiamanti; cancellare una delle attese non cancella le altre.
