# Event_recorder

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa soltanto la libreria standard OCaml. Dune serve per compilazione ed esecuzione.

```sh
dune build
dune exec ./main.exe
```

L'esempio usa N=2 e M=2. La prima registrazione contiene before=[20,30] e after=[30,40] (istanti in microsecondi). Il trigger ripetuto e il campione a 50 vengono ignorati. Dopo Rearm, la seconda registrazione contiene before=[] e after=[60,70]. Viene stampato lo stato dopo ogni evento.

Gli eventi sono elaborati esclusivamente nell'ordine delle chiamate a handle: anche a parita' di istante e' la posizione rispetto al trigger a determinare l'appartenenza a before o after. I campioni forniti devono avere valori float finiti.

La memoria interna conserva al massimo N+M riferimenti a campioni. Le code consentono aggiornamenti O(1); la produzione di uno snapshot Complete richiede O(N+M) tempo e spazio per le liste restituite. Gli snapshot trattenuti dal chiamante sono memoria esterna al registratore. Rearm elimina tutti i riferimenti interni ai campioni, senza invalidare gli snapshot gia' restituiti.
