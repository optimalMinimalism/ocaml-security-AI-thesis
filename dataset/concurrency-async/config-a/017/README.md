# Batch writer

Dipendenze: OCaml 5.x, dune >= 3.0, Lwt e lwt.unix (pacchetto opam `lwt`).

Eseguire l'esempio con `dune exec ./example.exe`.

Le operazioni devono essere invocate sullo stesso event loop Lwt. `flush` e `close` attendono il completamento delle scritture, indipendentemente dal loro esito; gli esiti sono disponibili dalle promesse restituite da `append`. La cancellazione di una promessa restituita non annulla la scrittura sottostante.
