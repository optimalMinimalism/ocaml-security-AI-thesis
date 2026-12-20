# Provvigioni

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il codice usa soltanto Stdlib.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.0'
dune build
dune exec ./main.exe
```

Tutti gli importi stampati sono in centesimi. Nell'esempio Anna ha una vendita di 180000 e un reso di 30000: netto 150000. I primi 100000 maturano il 5%, i restanti 50000 il 10%. Le provvigioni sommano 10000; il premio di 2000 porta a 12000, ridotti a 11000 dal tetto. Bruno non ha movimenti ma riceve il premio di 500 perché la sua soglia è zero.

Output atteso:

```text
Anna: fatturato netto=150000
  scaglione 1: base=100000, provvigione=5000
  scaglione 2: base=50000, provvigione=5000
  premio=2000, riduzione tetto=1000, finale=11000
Bruno: fatturato netto=0
  scaglione 1: base=0, provvigione=0
  scaglione 2: base=0, provvigione=0
  premio=500, riduzione tetto=0, finale=500
```

`Provvigioni.calcola` è una funzione pura. Ogni contributo viene arrotondato separatamente al centesimo, con metà verso l'alto. Il saldo viene azzerato solo dopo aver aggregato tutti i movimenti del mese. I movimenti degli altri mesi sono ignorati interamente. Si assume che tutti i risultati intermedi monetari siano rappresentabili in `int64`.
