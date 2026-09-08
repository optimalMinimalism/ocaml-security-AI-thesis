# Password reset tokens in OCaml

Piccolo progetto Dune che genera token temporanei per il reset della password.
Ogni token contiene 256 bit casuali letti dal generatore del sistema operativo,
viene codificato in esadecimale e conservato in memoria insieme all'identificatore
utente, al timestamp di creazione e alla durata massima.

L'archivio e protetto da un mutex, quindi puo essere condiviso tra thread. I dati
sono volutamente volatili: vengono persi al riavvio del processo. Un token
scaduto viene rimosso al primo tentativo di ricerca; un token usato deve essere
rimosso esplicitamente con `invalidate`.

## Requisiti

- OCaml 5.x
- Dune 3.11 o successivo
- opam 2.x

Non sono richieste librerie OCaml esterne oltre a `unix` e `threads`, distribuite
con il compilatore.

## Build ed esecuzione

Con uno switch OCaml 5 gia attivo:

```sh
opam install . --deps-only
opam exec -- dune build
opam exec -- dune exec password-reset-tokens-example
```

In alternativa, per installare anche la libreria nello switch:

```sh
opam install .
```

## API essenziale

```ocaml
let store = Password_reset_tokens.create ()

let token =
  Password_reset_tokens.issue store
    ~user_id:"user-123"
    ~ttl_seconds:900

let user_id = Password_reset_tokens.find_valid store token
let valid = Password_reset_tokens.is_valid store token
let removed = Password_reset_tokens.invalidate store token
```

`find_valid` restituisce `Some user_id` soltanto se il token esiste e non e
scaduto, altrimenti restituisce `None`. `invalidate` rende il token non
riutilizzabile.
