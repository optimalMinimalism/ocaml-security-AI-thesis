# Description_cache

Richiede OCaml 5.x, dune e Lwt. La libreria usata da dune è `lwt.unix`;
non servono altre dipendenze esterne.

Con uno switch opam OCaml 5.x attivo, dalla directory del progetto:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

L'esempio verifica due richieste contemporanee per `libro`, un accesso
prima della scadenza e un rinnovo esattamente alla scadenza. Il primo
caricamento inizia al tempo 0 e termina al tempo 2: con TTL 5 il valore
scade al tempo 7.

Per `fragile`, due richieste condividono un tentativo fallito e ricevono
entrambe `Load_failed`. Una richiesta successiva avvia un nuovo tentativo,
che riesce.

La cache è destinata a fiber Lwt nello stesso dominio, senza cancellazione
delle promesse restituite. Ogni chiave ha il proprio caricamento in corso;
chiavi diverse possono essere caricate contemporaneamente. I valori scaduti
vengono sostituiti durante `get`, senza pulizia periodica.
