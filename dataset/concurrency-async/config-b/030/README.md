# Quiz tournament

## Dipendenze e avvio

Richiede OCaml 5.x, dune >= 3.11 e Lwt >= 5.7. `lwt.unix` è incluso nel pacchetto opam `lwt`.

```sh
opam install 'ocaml>=5.0' 'dune>=3.11' 'lwt>=5.7'
dune build
dune exec ./demo.exe
dune runtest
```

Il demo iscrive Ada e Bruno, assegna a entrambi un punto ordinario e lascia scadere lo spareggio dopo 0,25 secondi: risultato `Draw ["Ada"; "Bruno"]`.

## Semantica

- Tutti i comandi e gli snapshot sono sincroni e non effettuano yield: usarli esclusivamente nello stesso dominio/event loop Lwt. Solo `await_finished` restituisce una promessa.
- Il timer parte all'apertura di ciascun turno. A parità temporale vale l'ordine effettivo di elaborazione dell'event loop; un comando non confronta autonomamente il timestamp con la scadenza.
- I timer vengono cancellati alla chiusura. Ogni callback controlla anche l'identificatore del turno, impedendo effetti di timer obsoleti.
- Gli snapshot non contengono soluzioni o scelte dei giocatori. Gli input con soluzione sono riservati al codice organizzatore, non al client pubblico.
- Gli identificatori sono stringhe confrontate con `String.compare`. Le iscrizioni ritirate rimangono nello storico e non possono essere riattivate.
- In Lobby un ritiro non conclude il torneo. Dopo l'avvio, un solo giocatore attivo vince immediatamente; nessun attivo implica `No_winner`. Nello spareggio si applica anzitutto la cardinalità dei candidati rimasti, anche se sono ancora attivi altri giocatori non ammessi.
- Un ritiro nel turno aperto elimina la risposta senza assegnarle punti; i punti dei turni già chiusi restano nello storico. Lo spareggio non assegna punti.
- Nel pareggio dello spareggio sono elencati tutti i candidati rimasti, non soltanto quelli che hanno risposto correttamente.
- La classifica finale include tutti e soli i giocatori attivi, anche quelli non ammessi allo spareggio. È ordinata per punti decrescenti e poi identificatore.
- La cancellazione di un singolo `await_finished` non cancella la promessa condivisa.
