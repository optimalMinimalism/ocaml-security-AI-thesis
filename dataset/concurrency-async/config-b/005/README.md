# Export_session

Richiede OCaml 5.x, dune >= 3.0 e lwt con supporto Unix.

```sh
opam install 'ocaml>=5.0' 'dune>=3.0' lwt
dune exec ./main.exe
```

La prima sessione viene messa in pausa durante le preparazioni iniziali: un elemento fallisce, attende il retry durante la pausa e riparte alla ripresa, prima della pubblicazione. La seconda sessione viene annullata con una preparazione attiva; il rapporto attende la sua conclusione e il secondo elemento diventa Skipped.

`snapshot` restituisce una fotografia immutabile in ordine di ingresso. `await` restituisce il rapporto conclusivo; non cancellare la promessa restituita. Le callback possono sollevare eccezioni sia sincrone sia asincrone. Tutte le operazioni devono essere eseguite nello stesso dominio cooperativo Lwt. Una callback che non termina impedisce la conclusione della sessione: le preparazioni attive non vengono cancellate.
