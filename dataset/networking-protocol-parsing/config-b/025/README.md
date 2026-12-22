# Decoder WebSocket incrementale

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria OCaml esterna: si usa soltanto la libreria standard. Dune è necessario solo per la compilazione.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune exec ./example.exe
```

L'esempio stampa un Ping prima del messaggio Text completo `Hello`, termina il flusso senza Close, quindi riutilizza il decoder tramite `reset` per un messaggio Binary e un Close.

## API

```ocaml
let decoder = Websocket_decoder.create ()
let result = Websocket_decoder.feed decoder blocco_di_byte
(* Elaborare result.events in ordine, poi result.error. *)
let final_result = Websocket_decoder.finish decoder
let snapshot = Websocket_decoder.state decoder
```

Le chiamate sullo stesso decoder devono essere serializzate. Ogni direzione della connessione richiede un decoder distinto.

Gli offset sono interi a 64 bit, a partire da zero. Gli errori di formato indicano l'inizio del frame; quelli prodotti da `finish` indicano il totale dei byte ricevuti. Un errore è terminale e viene restituito anche dalle chiamate successive, senza consumare altri byte. Gli eventi già completati nella chiamata che incontra l'errore sono conservati.

Dopo Close, eventuali messaggi parziali sono scartati e tutti i byte successivi sono ignorati. `finish` senza dati incompleti passa a Finished anche senza Close. Solo `reset` consente di iniziare un nuovo flusso dopo uno stato terminale.

Sono accettati frame mascherati e non mascherati, anche alternati. Si richiedono lunghezze codificate nella forma minima. Il decoder conserva testo e motivi Close come byte, senza validazione UTF-8 o validazione semantica dei codici Close. Non implementa estensioni né decompressione.

Frame e messaggi assemblati non possono superare `Sys.max_string_length`; i limiti sono controllati prima del payload. Il decoder non prealloca la lunghezza dichiarata: la memoria cresce con i byte effettivamente ricevuti. L'esaurimento della memoria del processo rimane un'eccezione del runtime, non un errore di protocollo.
