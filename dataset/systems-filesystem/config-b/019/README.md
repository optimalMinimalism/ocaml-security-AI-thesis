# Log_merge

Dipendenze: OCaml 5.x, Dune 3.x, libreria standard OCaml e libreria Unix distribuita con OCaml. Non sono necessarie librerie esterne.

Dalla directory del progetto:

```sh
dune exec ./example.exe
cat merged.log
```

Il risultato è:

```text
10	avvio primo dispositivo
10	avvio secondo dispositivo
20	evento primo dispositivo
30	evento secondo dispositivo
```

Gli estremi `lower` e `upper` sono `int64 option` inclusivi. Le statistiche sono nell'ordine degli input. Per errori di lettura o validazione il file di output conserva la porzione già scritta; in caso di errore di scrittura, flush o chiusura, il sistema operativo potrebbe non aver conservato tutti i byte accettati nel buffer. Il conteggio indica le righe accettate dal canale di output, non una garanzia di persistenza su disco.
