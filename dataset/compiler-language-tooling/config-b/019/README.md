# Analisi delle variabili vive

Dipendenze: OCaml 5.x e Dune 3.x; non sono necessarie librerie oltre alla libreria standard OCaml.

Esecuzione dalla directory del progetto:

```sh
dune exec ./demo.exe
```

La dimostrazione contiene un ciclo con biforcazione, un blocco irraggiungibile e l'assegnazione `entry #1`, il cui risultato non è vivo. I predecessori e i successori descrivono l'intero grafo, inclusi i blocchi irraggiungibili. `LIVE_OUT` indica la situazione dopo il terminatore; gli usi del terminatore sono inclusi nella liveness prima dell'ultima istruzione. Un'assegnazione segnalata non viene rimossa.
