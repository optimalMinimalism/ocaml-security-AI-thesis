# Preventivi tipografia

Richiede OCaml 5.x, Dune >= 3.11, Dream, Yojson e Lwt (runtime usato da Dream).

## Installazione e avvio

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install 'dune>=3.11' dream yojson lwt
dune build
dune exec ./main.exe -- config.json
```

Il server ascolta su http://127.0.0.1:8080. La configurazione viene validata all'avvio; gli importi devono essere interi non negativi, la soglia positiva, lo sconto tra 0 e 100, i giorni non negativi e il costo `none` zero. Le chiavi sono quelle di config.json.

## Esempio

```sh
curl -i http://127.0.0.1:8080/quotes \
  -H 'Content-Type: application/json' \
  -d '{"copies":11,"pages":3,"format":"A4","color":"mono","binding":"spiral","urgent":true}'
```

Risposta HTTP 200:

```json
{"base_print_cents":231,"discount_cents":34,"binding_cents":1650,"urgency_cents":500,"total_cents":2347,"working_days":2}
```

Lo sconto è floor(231 × 15 / 100) = 34 centesimi. Non si applica alla rilegatura né all'urgenza. I giorni dipendono esclusivamente da `urgent`.

JSON malformato, campi mancanti o di tipo errato, copie/pagine non positive, opzioni sconosciute e overflow producono HTTP 400 con `{"error":"..."}`. Le opzioni sono sensibili alle maiuscole. I campi aggiuntivi sono ignorati; le chiavi duplicate vengono rifiutate.

Gli importi e i calcoli monetari usano Int64 con controllo degli overflow. Gli interi JSON in ingresso devono rientrare nel tipo `int` di OCaml, come richiesto dalla rappresentazione di Yojson.Basic; su piattaforme a 64 bit il massimo è 4611686018427387903. Gli importi in uscita sono numeri JSON Int64 senza conversione in virgola mobile.

`Quote.load_config` carica solo la configurazione. `Quote.routes : unit -> Dream.route list` costruisce le rotte; ogni richiesta calcola il proprio risultato senza memorizzare preventivi.
