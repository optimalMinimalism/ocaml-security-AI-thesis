Richiede OCaml 5.x e Dune 3.x; non usa librerie esterne. Eseguire `dune exec ./esempio.exe`. Gli importi sono in centesimi e i tassi in punti base.

Output:

```text
Mantieni quota
mese iniziale tasso interessi quota anticipo inutilizzato pagamento finale
1 120000 1200 1200 30000 0 0 31200 90000
2 90000 1200 900 30000 30000 0 60900 30000
3 30000 2400 600 30000 0 0 30600 0
Interessi: 2700; capitale rimborsato: 120000; estinzione: mese 3; anticipi non utilizzati: 0

Ricalcola quota
mese iniziale tasso interessi quota anticipo inutilizzato pagamento finale
1 120000 1200 1200 30000 0 0 31200 90000
2 90000 1200 900 30000 30000 0 60900 30000
3 30000 2400 600 15000 0 0 15600 15000
4 15000 2400 300 15000 0 0 15300 0
Interessi: 3000; capitale rimborsato: 120000; estinzione: mese 4; anticipi non utilizzati: 0
```
