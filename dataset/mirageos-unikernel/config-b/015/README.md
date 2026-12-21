# Simulatore irriguo MirageOS

Requisiti: OCaml 5, MirageOS 4, Lwt, Yojson, Uri, Cohttp-Mirage e i backend Unix Mirage KV. Il progetto usa `configurazione/configurazione.json` come configurazione di sola lettura e `stato.json` come snapshot nel dispositivo scrivibile. Installare Mirage e i pacchetti richiesti con opam; configurare il target Unix con un backend KV persistente, per esempio:

```sh
opam install mirage yojson cohttp-mirage uri
mkdir -p dati
mirage configure -t unix --configurazione=./configurazione --dati=./dati
make depend
make
./dist/irrigazione
```

I nomi delle opzioni dei backend e del binario possono dipendere dalla versione degli strumenti Mirage; consultare `mirage configure --help` e `./dist/irrigazione --help`. La directory `dati` deve rimanere invariata fra riavvii. Il backend deve conservare le scritture completate fra riavvii; una scrittura interrotta può richiedere il ripristino manuale dello snapshot. Uno snapshot malformato o incompatibile impedisce l'avvio. Non modificare la configurazione delle zone mentre esiste uno snapshot.

## Formati

La configurazione d'esempio specifica volumi in ml, portate in ml/s e durate in secondi. `esempi/snapshot.json` mostra il formato persistito versione 1; i campi `motivo_sospensione` e `zona_corrente` sono informativi e vengono ricalcolati dagli altri campi. Gli identificativi sono progressivi e i cicli terminali rimangono consultabili.

`POST /cicli` accetta `{"zone":[{"zona":"orto","durata_s":4},{"zona":"prato"}]}`; la durata omessa usa il valore predefinito. Il rabbocco accetta `{"volume_ml":1000}`. Gli errori di input restituiscono 400, gli identificativi assenti 404, le transizioni incompatibili 409 e gli errori di persistenza 503. `GET /stato` espone l'errore di persistenza; dopo un errore le modifiche e i tick sono arrestati fino al riavvio. I comandi sono confermati dopo la scrittura dello snapshot.

## Esempio

Con il servizio in ascolto su `localhost:8080`, creare rapidamente due cicli:

```sh
curl -s -X POST localhost:8080/cicli -d '{"zone":[{"zona":"orto"}]}'
curl -s -X POST localhost:8080/cicli -d '{"zone":[{"zona":"prato"}]}'
sleep 4
curl -s localhost:8080/stato
```

Il primo ciclo consuma 3000 ml in tre tick e resta sospeso per acqua con un secondo residuo; il secondo rimane in coda. Rabboccare e mettere manualmente in pausa il ciclo successivo:

```sh
curl -s -X POST localhost:8080/serbatoio/rabbocco -d '{"volume_ml":5000}'
sleep 2
curl -s -X POST localhost:8080/cicli/2/pausa
curl -s localhost:8080/stato
```

Arrestare e riavviare il processo usando la stessa directory `dati`. Il ciclo 2 resta in pausa, senza consumare acqua per il tempo trascorso a servizio spento. Riprenderlo e consultarne lo stato:

```sh
curl -s -X POST localhost:8080/cicli/2/riprendi
curl -s localhost:8080/cicli/2
```

I tick sono discreti; il timer attende un secondo fra iterazioni e non recupera il tempo perduto. La pausa mantiene il turno e blocca la coda. Il rabbocco riattiva solo una sospensione per acqua, non una pausa manuale.
