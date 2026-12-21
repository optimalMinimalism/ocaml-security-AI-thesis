# Piano prestito

Richiede OCaml 5.x e Dune 3.x; non usa librerie esterne alla libreria standard di OCaml. Eseguire `dune exec ./esempio.exe`.

Gli importi sono in centesimi e i tassi in punti base annuali. I tassi devono essere non negativi. I versamenti successivi all'estinzione non producono righe, ma sono compresi nel totale non utilizzato del riepilogo. La quota arrotondata per difetto può essere zero; l'eventuale residuo è rimborsato nell'ultimo mese.

Output dell'esempio:

```text
Mantieni_quota
mese iniziale tasso interessi quota anticipo inutilizzato pagamento finale
1 120000 1200 1200 30000 0 0 31200 90000
2 90000 1200 900 30000 20000 0 50900 40000
3 40000 2400 800 30000 0 0 30800 10000
4 10000 2400 200 10000 0 0 10200 0
interessi=3100 rimborsato=120000 estinzione=4 anticipi_non_utilizzati=0

Ricalcola_quota
mese iniziale tasso interessi quota anticipo inutilizzato pagamento finale
1 120000 1200 1200 30000 0 0 31200 90000
2 90000 1200 900 30000 20000 0 50900 40000
3 40000 2400 800 20000 0 0 20800 20000
4 20000 2400 400 20000 0 0 20400 0
interessi=3300 rimborsato=120000 estinzione=4 anticipi_non_utilizzati=0
```
