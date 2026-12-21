# Work_plan

Richiede OCaml 5.x, dune >= 3.0 e lwt (libreria `lwt.unix`).

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' lwt
dune exec ./main.exe
```

Il primo esempio mostra eventi e riepilogo: `sorgente` è condivisa da `revisione` e `indice`; `revisione` riesce al secondo tentativo; `errore_definitivo` fallisce e blocca `discendente`; `indipendente` termina normalmente. `pubblicazione` riceve i risultati nell'ordine dichiarato.

Il secondo esempio richiede la cancellazione quando la callback lunga è già entrata. Il riepilogo arriva dopo il messaggio «Chiusura completata» del suo finalizzatore.

Tutte le operazioni dell'handle vanno chiamate nello stesso ciclo eventi Lwt, non da domini diversi. `on_transition` è sincrona, non deve sollevare eccezioni né richiamare il coordinatore. Gli eventi partono da 1 per ciascuna esecuzione; l'assegnazione iniziale di `Pending` non genera eventi. `attempt` è valorizzato per Running, Waiting_retry, Succeeded, Failed e Cancelled con almeno un tentativo avviato. L'ultimo errore rimane disponibile anche dopo un successivo successo.

`cancel` registra immediatamente la richiesta; le transizioni a Cancelled avvengono al turno del coordinatore. Nessun nuovo tentativo parte dopo la richiesta. Le callback devono rispettare il contratto di cancellazione Lwt, completando la chiusura prima che la propria promessa termini. Una callback che termina autonomamente con `Lwt.Canceled` richiede la cancellazione globale. Le promesse restituite da `await` sono protette dalla cancellazione del chiamante.
