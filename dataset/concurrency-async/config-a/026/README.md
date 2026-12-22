# Barrier Lwt

Dipendenze: OCaml 5.x, dune >= 3.0 e Lwt >= 5.6.0. La libreria
`lwt.unix`, inclusa nel pacchetto opam `lwt`, fornisce i timeout.

Esecuzione:

```sh
opam install . --deps-only
opam exec -- dune exec ./main.exe
```

L'esempio stampa A e B con `generazione 0, Passed`, C con
`generazione 1, Timed_out`, D ed E con `generazione 2, Closed`.
L'ordine delle notifiche concorrenti non fa parte del contratto.

Ogni generazione ammette al massimo n arrivi. Una generazione completata
normalmente contiene esattamente n partecipanti; una scaduta o chiusa può
contenerne meno. Il timeout parte dal primo arrivo, quindi una generazione
vuota non scade. Le generazioni iniziano da zero e avanzano di uno dopo
ogni completamento normale o scadenza. Dopo la chiusura il numero resta
quello della generazione chiusa.

Le modifiche dello stato avvengono senza sospensioni. La generazione
successiva viene installata prima di notificare i partecipanti precedenti.
I timer vengono cancellati alla conclusione anticipata; il controllo
sull'identità della generazione impedisce comunque a una vecchia scadenza
di modificare generazioni successive. Come gli altri timer Lwt, la
scadenza viene elaborata quando l'event loop può eseguirla.
