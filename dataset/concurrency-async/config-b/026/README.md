# Barrier

Dipendenze: OCaml 5.x, dune >= 3.8, Lwt >= 5.6.0. La libreria `lwt.unix` è inclusa nel pacchetto opam `lwt`.

```sh
opam install . --deps-only
dune build
dune exec ./example.exe
```

Output:

```text
A: generazione 0, Passed
B: generazione 0, Passed
C: generazione 1, Timed_out
D: generazione 2, Closed
```

Le transizioni non sospendono l'esecuzione: registrazione, completamento e chiusura sono atomici rispetto agli altri task nello stesso event loop. Una generazione completata non viene modificata da una successiva chiusura.

Una generazione scaduta può contenere meno di n arrivi: gli arrivi successivi appartengono alla nuova generazione. Dopo la chiusura non vengono aperte ulteriori generazioni. I numeri sono rappresentati da `int` OCaml.

La cancellazione di una promessa restituita da `attend` riguarda soltanto quel chiamante: il suo arrivo resta conteggiato. Le altre promesse ricevono normalmente l'esito della generazione.
