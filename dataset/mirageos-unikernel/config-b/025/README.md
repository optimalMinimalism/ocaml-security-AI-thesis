# Irrigazione MirageOS / Unix

Simulazione esclusivamente software. OCaml 5.x, MirageOS 4.x. Il motore puro è in `engine.ml`, serializzazione e validazione in `codec.ml`, ordinamento/persistenza/timer in `service.ml`, HTTP in `routes.ml`.

## Compilazione

Da questa directory, con opam installato:

```sh
opam switch create . 5.2.1
opam install . --deps-only
# Il dune fornito permette anche di compilare solo motore e codec:
opam exec -- dune build
# Mirage genera i file dune e Makefile specifici del target:
opam exec -- mirage configure -t unix --net=socket
make depend
make build
mkdir -p var
IRRIGATION_STATE_DIR="$PWD/var" ./dist/irrigazione --http-port=8080
```

Il server HTTP del dispositivo Mirage usa la porta runtime `http-port`. Il backend Unix usa `Unix`, `lwt.unix` e `mirage-kv-mem`; questo adattatore non è destinato a Xen, Solo5 o altri target senza filesystem Unix. Il componente `Service.Make` può invece ricevere qualunque dispositivo `Mirage_kv.RW` conforme.

`IRRIGATION_STATE_DIR` deve essere una directory locale persistente, scrivibile, con filesystem che supporti rename atomico e fsync di file/directory. Il suo genitore deve già esistere. Usare **un solo processo** per directory. Non collocarla in una directory temporanea. La configurazione è letta tramite Mirage KV RO da `data/configurazione.json`; `stato.json` è scritto nella directory RW. Il backend dedicato rende durevole `set stato.json`, unica mutazione KV utilizzata dal servizio; le altre primitive ereditate dal KV in memoria non sono un filesystem persistente generale.

## Esempio con riavvio

Con directory `var` inizialmente vuota e servizio avviato:

```sh
sh examples/demo.sh prima
# Arrestare il processo, anche con Ctrl-C, quindi riavviarlo:
IRRIGATION_STATE_DIR="$PWD/var" ./dist/irrigazione --http-port=8080
# In un altro terminale:
sh examples/demo.sh dopo
```

Il primo ciclo consuma 200 ml, resta sull'orto con 1 secondo residuo e si sospende per acqua; il secondo mantiene la posizione in coda. La pausa manuale seguita dal rabbocco lascia il primo ciclo fermo. Il riavvio mantiene pausa, coda e prossimo identificativo 3. La ripresa completa entrambi i cicli: consumo rispettivamente 300 e 300 ml, volume finale 500 ml. Il tempo di spegnimento non viene recuperato.

Per provare direttamente il formato snapshot, a servizio spento si può copiare `examples/stato.json` in `var/stato.json`: rappresenta l'istante prima della pausa manuale nell'esempio. Non farlo sopra dati da conservare.

## API

- `POST /cicli`: `{"zone":[{"zona":"orto","durata_s":3},{"zona":"prato"}]}`. La durata omessa usa il valore configurato; 201 con identificativo e ciclo.
- `POST /cicli/1/pausa`, `/riprendi`, `/annulla`: corpo vuoto oppure `{}`; 200.
- `POST /serbatoio/rabbocco`: `{"volume_ml":500}`; 200 con `aggiunto_ml`, limitato alla capacità.
- `GET /stato`, `GET /cicli/1`: 200, volume, avanzamento e stato del servizio.

Identificativo assente: 404; transizione incompatibile: 409; JSON o valori non validi: 400; corpo oltre 64 KiB: 413; comandi dopo un errore di persistenza: 503. Le risposte sono JSON. Pause e riprese sono consentite soltanto sulla testa non terminale; l'annullamento è consentito anche in coda. Riprendere con acqua insufficiente lascia il ciclo sospeso per acqua. Un rabbocco non elimina una pausa manuale.

## Tempo, snapshot ed errori

Ogni secondo completo di esecuzione consuma esattamente la portata della zona, senza consumi parziali. La zona successiva può avere una portata diversa. Dopo il consumo il motore completa subito la zona, seleziona la successiva e verifica l'acqua. Pausa e ripresa invalidano il timer precedente; non vengono recuperati tick mancanti e le pause non accumulano tick. La latenza di persistenza può rallentare il simulatore, ma non genera recuperi accelerati.

Un mutex ordina comandi, tick e letture; ogni comando valido, anche un rabbocco effettivo di zero, salva prima della risposta. Le letture e i comandi rifiutati non salvano. I cicli terminali rimangono nello snapshot. Gli interi devono rientrare negli interi OCaml; il consumo massimo pianificato viene controllato contro overflow.

Lo snapshot versione 1 include configurazione, volume, prossimo identificativo, coda ordinata e tutti i cicli con indice zero-based, residuo e consumo. `examples/stato.json` ne documenta il formato completo. Non contiene timestamp: al riavvio il prossimo tick richiede un nuovo secondo completo. Una configurazione diversa dallo snapshot viene rifiutata, evitando reinterpretazioni silenziose di portate o capacità.

Una scrittura usa file temporaneo, fsync, rename e fsync della directory. Alla prima eccezione o errore KV il servizio congela l'ultimo stato confermato, interrompe i tick e pubblica l'errore tramite GET; non continua con stato solo in memoria. Se un errore avviene dopo il rename, il disco può già contenere il nuovo snapshot: riavviare e verificare GET prima di ritentare comandi. Non sono previste chiavi di idempotenza HTTP.

Uno snapshot illeggibile o incoerente non viene sovrascritto: GET segnala l'errore e mostra soltanto lo stato iniziale di ripiego, non un ripristino riuscito. Errori nell'apertura della directory RW o nella configurazione impediscono invece l'avvio. Riparare il supporto o ripristinare un backup a servizio spento.

L'API non implementa autenticazione o TLS: esporla soltanto su una rete fidata o dietro un proxy autenticato.
