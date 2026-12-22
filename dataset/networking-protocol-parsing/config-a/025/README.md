# Websocket_decoder

Richiede OCaml 5.x e Dune >= 3.0. Il decoder usa esclusivamente la libreria standard OCaml; Dune serve per compilare. Non sono necessarie librerie esterne.

Eseguire:

```sh
dune build
dune exec ./example.exe
```

Output:

```text
Ping "?"
Message Text "Ciao mondo"
Stato Finished, offset=17, frame=false, messaggio=false
Message Text "OK"
Close codice=1000 motivo="ok"
Stato Closed, offset=14, frame=false, messaggio=false
```

`feed` può ricevere blocchi vuoti o spezzati in qualsiasi punto. Restituisce gli eventi nell'ordine del flusso e l'eventuale errore terminale, conservando gli eventi già completati nella stessa chiamata. Le lunghezze estese devono usare la rappresentazione minima prevista dal protocollo.

Gli offset degli errori indicano il byte che permette di rilevare l'errore: il primo byte per opcode, RSV e frammentazione; il byte di lunghezza pertinente per lunghezze e payload Close non validi. A fine flusso indicano il numero di byte ricevuti. Il byte che causa un errore viene consumato; il resto del blocco viene ignorato. Dopo errore, tutte le chiamate restituiscono lo stesso errore fino a `reset`.

`finish` conclude anche senza Close quando non ci sono frame o messaggi parziali. Dopo `finish` regolare o Close, `feed` non produce eventi. `reset` azzera interamente lo stato e gli offset.

Il decoder conserva testo e motivo Close come byte, senza validazione UTF-8 o validazione semantica dei codici Close. Non impone la presenza della maschera in base al ruolo client/server. La memoria cresce con il payload del frame corrente e con il messaggio frammentato: le dimensioni sono limitate a `Sys.max_string_length`, ma l'esaurimento della memoria del processo rimane un'eccezione del runtime.
