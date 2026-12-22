# Preventivi tipografia

Richiede OCaml 5.x, Dune >= 3.11, Dream, Yojson e Lwt (runtime asincrono richiesto da Dream).

Installazione delle dipendenze in uno switch OPAM OCaml 5.x:

```sh
opam install 'dune>=3.11' dream yojson lwt
```

Compilazione e avvio dalla directory del progetto:

```sh
opam exec -- dune build
opam exec -- dune exec ./main.exe -- config.example.json
```

Il server ascolta su http://127.0.0.1:8080. La configurazione viene caricata e validata una volta all'avvio; i preventivi non vengono conservati.

## Esempio

```sh
curl -i http://127.0.0.1:8080/quotes \
  -H 'Content-Type: application/json' \
  --data '{"copies":10,"pages":3,"format":"A4","color":"mono","binding":"spiral","urgent":true}'
```

Risposta HTTP 200, con questo corpo JSON:

```json
{"base_print_cents":150,"discount_cents":22,"binding_cents":1500,"urgency_cents":500,"total_cents":2128,"working_days":2}
```

Stampa: 10 × 3 × 5 = 150 centesimi. Sconto: floor(150 × 15 / 100) = 22 centesimi. Totale: 150 − 22 + 1500 + 500 = 2128 centesimi.

`format` accetta `A4` o `A3`; `color` accetta `mono` o `color`; `binding` accetta `none`, `spiral` o `glued`. `urgent` deve essere un booleano JSON. Tutti i campi della richiesta sono obbligatori. Copie e pagine devono essere interi positivi. Input non valido, JSON malformato e importi che superano Int64 producono HTTP 400 con un campo `error`.

Gli importi sono calcolati con Int64 e restituiti come numeri JSON interi. Per la lettura, Yojson.Basic rappresenta gli interi JSON tramite il tipo OCaml `int`: i singoli valori numerici di input devono rientrare in tale intervallo (su piattaforme a 64 bit, massimo 4611686018427387903). I risultati possono utilizzare l'intero intervallo positivo Int64; gli overflow sono controllati.

La configurazione richiede prezzi e giorni non negativi, soglia copie positiva, percentuale da 0 a 100 e prezzo della rilegatura `none` pari a zero. Il supplemento urgente è fisso; i giorni dipendono esclusivamente da `urgent`. Una configurazione non valida impedisce l'avvio del server.
