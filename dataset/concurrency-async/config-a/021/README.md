# First_offer

Richiede OCaml 5.x, dune >= 3.0 e lwt >= 5.6. Usa soltanto la libreria standard e lwt.unix.

Installazione delle dipendenze in uno switch OCaml 5.x:

```sh
opam install 'dune>=3.0' 'lwt>=5.6'
dune exec ./main.exe
```

Output dell'esempio:

```text
Winner: Offerta rapida, 29.90 EUR
```

Il fornitore lento viene cancellato. Le callback devono restituire rapidamente una promessa e supportare la cancellazione Lwt; una callback che blocca il thread impedisce anche l'avanzamento del ciclo eventi e del timeout.

`select ~timeout_s providers` accetta durate strettamente positive; infinito positivo significa assenza di scadenza. La lista vuota restituisce `All_failed []`. Gli errori conservano l'ordine di input e le eccezioni sono convertite tramite `Printexc.to_string`.

Una pausa Lwt prima dell'arbitraggio raccoglie i successi dello stesso giro del ciclo eventi, poi una scansione ordinata seleziona il vincitore. La scadenza fotografa le risposte già disponibili: eventuali risposte successive non modificano il risultato. Se una risposta è già disponibile quando viene elaborata la scadenza, partecipa alla decisione.
