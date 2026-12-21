# Fulfillment

Richiede OCaml 5.x, Dune, Dream, Yojson e Lwt (usata da Dream). Mutex proviene dalla libreria standard threads. Tutti i dati rimangono in memoria e si perdono al riavvio.

## Compilazione e avvio

Dalla directory del progetto, con opam installato:

```sh
opam switch create . 5.2.1
eval $(opam env)
opam install . --deps-only -y
dune build
dune exec fulfillment-server
```

Il server ascolta su http://127.0.0.1:8080. Il catalogo iniziale è A=0, B=2; si configura in bin/main.ml.

## Esempio minimo

Eseguire su un server appena avviato, in questo ordine:

```sh
# Ordine 1: waiting. Le due righe A vengono aggregate in quantity=2.
curl -sS -X POST http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"lines":[{"sku":"A","quantity":1},{"sku":"A","quantity":1}]}'

# Ordine 2: waiting, richiede una unità A.
curl -sS -X POST http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"lines":[{"sku":"A","quantity":1}]}'

# Ricevimento: A=2, allocated=2; reserved_order_ids=[1].
curl -sS -X POST http://127.0.0.1:8080/stock/receipts \
  -H 'Content-Type: application/json' \
  -d '{"lines":[{"sku":"A","quantity":2}]}'

# Conferma ordine 1: confirmed, allocazioni mantenute.
curl -sS -X POST http://127.0.0.1:8080/orders/1/confirm

# Annulla ordine 1: libera due unità; ordine 2 passa a reserved.
curl -sS -X POST http://127.0.0.1:8080/orders/1/cancel
curl -sS http://127.0.0.1:8080/orders/2

# Conferma e spedisce ordine 2.
curl -sS -X POST http://127.0.0.1:8080/orders/2/confirm
curl -sS -X POST http://127.0.0.1:8080/orders/2/ship

# Ripetere ship non cambia giacenza o cronologia.
curl -sS -X POST http://127.0.0.1:8080/orders/2/ship
curl -sS http://127.0.0.1:8080/stock
```

Magazzino finale: A ha on_hand=1, allocated=0, available=1; B ha on_hand=2, allocated=0, available=2. L'ordine 2 ha cronologia waiting, reserved, confirmed, shipped, con sequence rispettivamente 2, 6, 7, 8. I sequence sono globali; possono esserci intervalli nella cronologia di un singolo ordine.

Ogni riesame visita tutti gli ordini waiting in ordine di arrivo: un ordine non soddisfacibile viene saltato. Le disponibilità vengono aggiornate dopo ogni prenotazione. Gli ordini confirmed mantengono le allocazioni fino ad annullamento o spedizione.

Gli endpoint di transizione richiedono un corpo completamente vuoto. JSON accetta esattamente i campi documentati, senza campi duplicati o aggiuntivi. Quantità, identificativi e contatori usano int OCaml; valori non rappresentabili e somme che superano max_int producono HTTP 400. Prodotti o ordini sconosciuti producono 404, transizioni vietate 409. Gli errori applicativi restituiscono {"error":"..."}.

Lo stato è composto da mappe persistenti. Ogni richiesta opera su una copia logica privata sotto Mutex e pubblica il nuovo stato solo a operazione completata. Un errore scarta anche modifiche intermedie, contatori e cronologia. Lettura del corpo HTTP e invio della risposta avvengono fuori dalla sezione critica. Le risposte sono snapshot coerenti; una richiesta successiva può naturalmente modificare lo stato prima che una risposta precedente venga consegnata.
