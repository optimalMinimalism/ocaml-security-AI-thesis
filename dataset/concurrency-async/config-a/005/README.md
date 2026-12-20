Richiede OCaml 5.x, Dune >= 3.0 e Lwt con lwt.unix.

Installazione delle dipendenze:

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' lwt
```

Esecuzione:

```sh
dune exec ./main.exe
```

La prima sessione fallisce al primo tentativo, lascia decorrere il timer durante una pausa, avvia il retry dopo resume e viene nuovamente sospesa prima che termini la preparazione. La pubblicazione parte soltanto dopo l'ultimo resume.

La seconda sessione viene annullata con una preparazione attiva: attende il suo completamento, conserva il relativo artefatto e marca Skipped l'elemento mai avviato.

Le funzioni di controllo e snapshot sono sincrone. Usare il modulo nello stesso dominio con concorrenza cooperativa Lwt. Le callback devono restituire promesse senza bloccare il dominio. Non cancellare la promessa restituita da await.
