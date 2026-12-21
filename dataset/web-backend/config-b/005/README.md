# Fulfillment API

## Dipendenze e avvio

Servono OCaml 5.x, Dune >= 3.11, Dream e Yojson. `threads` appartiene alla distribuzione OCaml; Lwt viene installata come dipendenza di Dream.

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install 'dune>=3.11' dream yojson
dune build
dune exec ./main.exe
```

Il server ascolta su `127.0.0.1:8080`. Il catalogo iniziale, definito in `main.ml`, contiene A con giacenza 1 e B con giacenza 0. Ogni riavvio azzera ordini e cronologia.

## Esempio minimo

Eseguire su un server appena avviato:

```sh
# Ordine 1: le righe duplicate vengono aggregate in A=2; stato waiting.
curl -sS -X POST http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"lines":[{"sku":"A","quantity":1},{"sku":"A","quantity":1}]}'

# Ricevimento: on_hand=2, allocated=2; reserved_order_ids=[1].
curl -sS -X POST http://127.0.0.1:8080/stock/receipts \
  -H 'Content-Type: application/json' \
  -d '{"lines":[{"sku":"A","quantity":1}]}'

# Ordine 1: confirmed; le allocazioni restano invariate.
curl -sS -X POST http://127.0.0.1:8080/orders/1/confirm

# Ordine 2: waiting, poiché A è interamente allocato.
curl -sS -X POST http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"lines":[{"sku":"A","quantity":1}]}'

# Annulla 1, libera A e riserva automaticamente l'ordine 2.
curl -sS -X POST http://127.0.0.1:8080/orders/1/cancel
curl -sS http://127.0.0.1:8080/orders/2

# Conferma e spedisce 2: A termina con on_hand=1, allocated=0.
curl -sS -X POST http://127.0.0.1:8080/orders/2/confirm
curl -sS -X POST http://127.0.0.1:8080/orders/2/ship

# Ripetizione senza ulteriori effetti o eventi di cronologia.
curl -sS -X POST http://127.0.0.1:8080/orders/2/ship
curl -sS http://127.0.0.1:8080/stock

# Transizione vietata: 409 con {"error":...}.
curl -i -X POST http://127.0.0.1:8080/orders/2/cancel
```

## Semantica

Gli identificativi e gli indici di arrivo partono da 1. La sequenza della cronologia è globale e parte da 1. Le righe e il magazzino sono ordinati secondo `String.compare`. I ricevimenti restituiscono `{ "stock": [...], "reserved_order_ids": [...] }`, con gli identificativi in ordine di allocazione.

Le quantità sono interi OCaml positivi; anche somme, giacenze e contatori devono rientrare in `max_int`. Overflow, JSON non valido, campi obbligatori assenti, campi duplicati e identificativi non decimali positivi producono 400. SKU sconosciuti e ordini assenti producono 404. Le route di transizione richiedono un corpo realmente vuoto. Eventuali campi JSON aggiuntivi sono ignorati.

Ogni operazione sullo stato avviene sotto mutex, senza sospensioni asincrone. Le modifiche vengono preparate su uno snapshot con mappe persistenti e pubblicate soltanto dopo il successo dell'intera operazione e della serializzazione. Gli errori non consumano identificativi o sequenze e non pubblicano modifiche parziali. La lettura del corpo HTTP avviene prima di acquisire il mutex; l'ordine di arrivo è quello di esecuzione delle creazioni sotto mutex.

La riesamina visita tutti gli ordini waiting in ordine di arrivo e salta quelli non soddisfacibili. Ogni allocazione è integrale e aggiorna immediatamente le disponibilità dello snapshot. La spedizione riduce giacenza e allocazioni della stessa quantità, quindi non cambia la disponibilità e non richiede una nuova riesamina.
