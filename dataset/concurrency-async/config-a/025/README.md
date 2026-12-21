# Work_plan

Richiede OCaml 5.x, dune >= 3.8 e lwt >= 5.7 (incluso lwt.unix).

Installazione ed esecuzione:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

Il primo esempio stampa tutte le transizioni e il riepilogo ordinato: sorgente, revisione, indice e pubblicazione riescono; revisione usa due tentativi e conserva l'ultimo errore; errore fallisce dopo due tentativi; discendente risulta Blocked; indipendente riesce. Revisione e indice condividono sorgente. Gli inputs di pubblicazione rispettano l'ordine revisione, indice. L'interleaving degli eventi dipende dai timer, mentre ogni scelta di avvio seleziona il primo Ready nell'ordine del piano.

Il secondo esempio attende che la callback sia effettivamente entrata, cancella il piano due volte, mostra lo snapshot e attende la chiusura asincrona. Entrambi i lavori risultano Cancelled; solo lavorazione ha avviato un tentativo. La stampa della chiusura precede il riepilogo finale.

Gli eventi sono numerati da uno per ciascun handle. Pending iniziale non genera eventi. Ready espone il prossimo tentativo; Waiting_retry espone il tentativo appena fallito. Blocked identifica una dipendenza diretta che impedisce l'avvio. Ogni entry conserva separatamente tentativi avviati, risultato e ultimo errore, anche dopo un successivo successo o una cancellazione.

Il coordinatore usa un singolo ciclo eventi Lwt. Le callback devono cooperare con Lwt, supportare la cancellazione e completare la propria chiusura prima che la promessa cancellata termini. Una callback che solleva autonomamente Lwt.Canceled cancella l'intero piano. on_transition deve terminare normalmente e non richiamare il coordinatore. I ritardi devono essere finiti e non negativi. await protegge la promessa condivisa dalla cancellazione dei singoli osservatori e attende anche le attività in chiusura.
