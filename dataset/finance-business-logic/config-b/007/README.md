# Provvigioni mensili

Dipendenze: OCaml 5.x e Dune 3.x; nessuna libreria esterna oltre a Stdlib.

Eseguire l'esempio con:

```sh
dune exec ./main.exe
```

Output atteso:

```text
Venditore: anna
Fatturato netto: 150000 centesimi
Scaglione 1: base 100000, provvigione 5000 centesimi
Scaglione 2: base 50000, provvigione 5000 centesimi
Premio: 2000
Riduzione tetto: 2000
Provvigione finale: 10000 centesimi
```
