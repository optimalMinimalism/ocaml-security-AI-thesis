# Bus_scheduler

Richiede OCaml 5.x e Dune >= 3.0. L'unica libreria necessaria è la libreria standard OCaml, collegata automaticamente. Non occorrono pacchetti OCaml aggiuntivi.

Esecuzione:

```sh
dune build
dune exec ./example.exe
```

Output:

```text
0 Started A
2 Cancelled C
cancelled=true
3 Expired B
10 Completed A
now=10 idle=true waiting=0
```

A occupa il bus senza interruzioni fino a 10. B ha priorità numerica inferiore, ma non può interrompere A: potrebbe ancora finire entro il termine partendo a 2, mentre scade a 3. C viene cancellata mentre attende il rilascio.

Lo stato è immutabile. Usare lo stato restituito da `step` per il comando successivo. In caso di errore il comando non viene applicato e non viene restituito alcun avanzamento parziale.

Le richieste con termine incompatibile con durata o rilascio sono accettate e scadono al rilascio. Durate non positive, tempi negativi e somme release + duration non rappresentabili vengono rifiutati. Gli identificatori restano riservati per tutta la simulazione dopo un Submit riuscito.

Gli eventi autonomi al timestamp di un comando vengono elaborati prima del comando stesso: una richiesta che viene avviata o scade esattamente al timestamp di Cancel non è più cancellabile. Comandi distinti con lo stesso timestamp mantengono il proprio ordine di esecuzione.

La coda usa liste e ogni selezione richiede una scansione lineare. La simulazione salta direttamente agli istanti autonomi, senza iterare sui singoli microsecondi.
