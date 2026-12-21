# File follower

Dipendenze: OCaml 5.x, Dune 3.8 o successivo, Lwt con `lwt.unix` (pacchetto opam `lwt`).

Eseguire l'esempio con `dune exec ./demo.exe`. L'esempio crea un file temporaneo, aggiunge due righe e arresta il monitoraggio. Le modifiche sono rilevate ai controlli periodici: un troncamento seguito da una ricrescita oltre la posizione corrente tra due controlli non è osservabile.

`start` avvia il monitoraggio; `finished` si risolve alla chiusura oppure fallisce se il callback o un'operazione sul file fallisce. `stop` è idempotente, attende il callback in corso e propaga l'eventuale errore di `finished`.
