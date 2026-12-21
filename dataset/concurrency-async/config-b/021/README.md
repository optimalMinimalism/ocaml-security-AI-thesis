# First_offer

Richiede OCaml 5.x, dune >= 3.0 e il pacchetto opam `lwt` (che include `lwt.unix`). Non richiede altre librerie.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0' lwt
dune exec ./main.exe
```

L'esempio simula tre fornitori tramite `Lwt_unix.sleep`: uno fallisce, `Rapido` vince con 29.90 EUR e la richiesta a `Lento` viene cancellata.

`select ~timeout_s providers` restituisce una promessa di `Winner`, `All_failed` oppure `Timed_out`. Una lista vuota produce `All_failed []`. Le eccezioni sincrone e asincrone delle callback diventano stringhe tramite `Printexc.to_string`.

I nomi devono essere distinti. Le callback devono essere cooperative, non bloccare il ciclo eventi e supportare la cancellazione Lwt. Il timeout deve essere finito e strettamente positivo, altrimenti viene sollevata `Invalid_argument`.

Dopo una notifica, il selettore cede il controllo con `Lwt.pause` e controlla le risposte nell'ordine di input: i successi disponibili nello stesso passaggio vengono così risolti deterministicamente. Se alla verifica anche il timer globale risulta scaduto, prevale `Timed_out`. Le richieste residue e il timer vengono cancellati anche quando il chiamante cancella la promessa restituita.
