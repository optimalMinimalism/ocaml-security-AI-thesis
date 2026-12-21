Richiede OCaml 5.x e Dune 3.x; non servono librerie oltre alla Stdlib.

Eseguire `dune exec ./main.exe` dalla directory del progetto. Gli importi sono in centesimi. Risultato atteso:

```text
giorno=1 conto=A iniziale=10000 entrate=0 uscite=0 finale=10000
giorno=1 conto=B iniziale=2000 entrate=1000 uscite=0 finale=3000
giorno=2 conto=A iniziale=10000 entrate=0 uscite=6000 finale=4000
giorno=2 conto=B iniziale=3000 entrate=7000 uscite=0 finale=10000
giorno=3 conto=A iniziale=4000 entrate=0 uscite=0 finale=4000
giorno=3 conto=B iniziale=10000 entrate=1000 uscite=0 finale=11000
consolidato giorno=1 saldo=13000
consolidato giorno=2 saldo=14000
consolidato giorno=3 saldo=15000
sotto soglia giorno=2 conto=A saldo=4000 soglia=5000
sotto soglia giorno=3 conto=A saldo=4000 soglia=5000
```
