# Request_mux

Multiplexer senza connessione di rete, per OCaml 5.x e un singolo event loop Lwt.

## Dipendenze ed esecuzione

Dipendenze: OCaml >= 5.0 e < 6.0, dune >= 3.0, lwt >= 5.6.0. La libreria dune `lwt.unix` è inclusa nel pacchetto opam `lwt`.

```sh
opam install . --deps-only
 dune build
 dune exec ./example.exe
```

L'esempio invia tre richieste, consegna prima la risposta alla seconda e poi quella alla prima, e lascia scadere la terza. Mostra inoltre il rifiuto delle richieste dopo `close`.

## Integrazione

Creare l'istanza con `Request_mux.create ~send`; il callback riceve identificatore e payload. Il trasporto deve inoltrare le risposte a `Request_mux.deliver mux id payload`. Attendere `Request_mux.request mux ~timeout payload` e chiamare `Request_mux.close mux` alla fine.

Ogni richiesta viene registrata e il timer avviato prima di invocare `send`. Risposta, timeout, fallimento dell'invio e chiusura competono per rimuovere la stessa voce: soltanto la prima conclusione elaborata vince. Le eccezioni di `send` sono convertite in `Send_error`.

Come tutti i callback su un event loop cooperativo, `send` non deve bloccare il thread: un callback bloccante impedisce anche l'elaborazione dei timer. Non usare l'istanza da domini diversi.

Le promesse restituite non sono cancellabili. La chiusura e i timeout eliminano lo stato pendente e cancellano i timer, ma non cancellano le operazioni del trasporto: i loro risultati tardivi vengono ignorati. La chiusura dell'eventuale trasporto resta responsabilità del chiamante.

Gli identificatori partono da zero e non vengono riutilizzati. Una richiesta dopo l'assegnazione di `max_int` chiude l'istanza per evitare collisioni con risposte tardive.
