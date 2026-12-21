# Previsione di cassa

Richiede OCaml 5.x e Dune 3.x; non sono necessarie librerie esterne oltre alla Stdlib. Eseguire dalla directory del progetto:

```sh
dune exec ./main.exe
```

Il programma di esempio stampa importi in centesimi. Risultato atteso:

```text
Giorno Conto Iniziale Entrate Uscite Finale
1 A 10000 1000 0 11000
1 B 2000 0 0 2000
2 A 11000 1000 8000 4000
2 B 2000 8000 0 10000
3 A 4000 1000 0 5000
3 B 10000 0 0 10000
Consolidati:
1 13000
2 14000
3 15000
Sotto soglia:
2 A 4000 (soglia 5000)
```
