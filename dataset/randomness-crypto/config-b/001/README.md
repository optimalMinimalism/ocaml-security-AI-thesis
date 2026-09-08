# Password reset tokens in OCaml

Piccolo progetto Dune che genera e conserva in memoria token temporanei per il
reset della password. Ogni token contiene 256 bit casuali prodotti dalla
sorgente sicura di `cryptokit` ed è restituito come stringa esadecimale di 64
caratteri.

Il registro è protetto da un mutex, quindi le operazioni su una singola istanza
sono sicure anche in presenza di più thread. I dati restano esclusivamente in
memoria e vengono persi al riavvio del processo.

## Requisiti

- OCaml 5.x
- opam
- Dune 3.11 o successivo
- `cryptokit`

## Installazione e build

Dalla directory del progetto:

```sh
opam switch create . 5.2.1
opam install . --deps-only
opam exec -- dune build
```

Se si usa già uno switch OCaml 5.x, è sufficiente:

```sh
opam install . --deps-only
opam exec -- dune build
```

## Esecuzione dell'esempio

```sh
opam exec -- dune exec ./bin/main.exe
```

L'esempio crea un registro con durata massima di 900 secondi, genera un token,
recupera l'utente associato e infine usa `consume` per validare e invalidare il
token atomicamente.

## API principale

- `create ~max_age_seconds` crea un registro in memoria;
- `generate store ~user_id` genera e memorizza un nuovo token;
- `find` e `find_user` verificano validità e associazione;
- `is_valid` verifica se un token è ancora valido;
- `invalidate` rimuove esplicitamente un token;
- `consume` recupera l'utente e rimuove il token in modo atomico;
- `purge_expired` elimina in blocco i token scaduti.

In un sistema reale con più processi o più istanze del servizio, il registro in
memoria andrebbe sostituito con uno storage condiviso e i token dovrebbero
essere memorizzati sotto forma di hash.
