# Power_controller

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: soltanto la libreria standard OCaml. Dune è lo strumento di compilazione.

```sh
dune build
dune exec ./example.exe
```

Il controllore è immutabile: `create config` restituisce `Ok controller` oppure `Error messaggi`; `step controller evento` restituisce `Ok (nuovo_controller, uscita)` oppure un errore di input. Conservare il nuovo controllore per l'evento successivo. `snapshot` restituisce l'ultima uscita, inizialmente tutta disattivata.

L'esempio qualifica la sorgente a 100 ms, la perde a 150 ms, collega la batteria a 170 ms, disabilita i secondari a 200 ms, riqualifica l'esterno fra 250 e 350 ms e lo ricollega a 370 ms. La ricarica parte sul campione di ingresso in External e termina a 500 ms.

## Semantica temporale

Ogni campione vale all'istante indicato. Non vengono ricostruite transizioni intermedie in assenza di eventi. Ogni nuova fase temporizzata inizia all'istante dell'evento che la avvia, anche quando tale evento arriva dopo una precedente scadenza. Con durate positive ogni evento produce al massimo una transizione di stato.

La scomparsa dell'esterno prevale sulla scadenza della sua qualificazione e annulla anche un trasferimento verso l'esterno che scade nello stesso evento. Una cancellazione resta memorizzata fino alla fine del trasferimento; la disponibilità della batteria viene valutata sul campione di fine intervallo. Una ricomparsa dell'esterno non cambia la destinazione di un trasferimento già diretto alla batteria. Al rientro in Battery, una nuova qualificazione esterna può iniziare dal successivo evento.

Stop accettato apre tutti i collegamenti e rimuove i temporizzatori anche in corrispondenza di una scadenza. Gli eventi con percentuali non finite, fuori intervallo o istanti decrescenti sono invece rifiutati, incluso Stop. Gli istanti uguali sono ammessi. Il calcolo delle scadenze gestisce l'intero intervallo degli istanti int64 senza overflow.

La memoria dei secondari viene aggiornata anche in Off e durante i trasferimenti; ogni Start efficace la reinizializza. La memoria di ricarica è sempre disattivata fuori da External. Le transizioni nell'uscita e nello snapshot appartengono soltanto all'ultimo evento accettato.
