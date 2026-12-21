# Piano_prestito

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa soltanto la libreria standard di OCaml; non occorrono librerie esterne. Dune è lo strumento di compilazione.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./demo.exe
```

La funzione pubblica è `Piano_prestito.simula : parametri -> piano`. Tutti gli importi sono `int64` in centesimi; anche i tassi sono `int64`, espressi in punti base annuali: 1200 punti base equivalgono al 12%.

Gli interessi si calcolano sul residuo all'inizio del mese. Seguono la quota ordinaria e l'anticipo. La quota iniziale è arrotondata per difetto; l'ultima scadenza contrattuale assorbe tutto il residuo. In modalità `Ricalcola_quota`, ogni anticipo effettivo positivo modifica la quota dal mese successivo. Un anticipo nullo non provoca ricalcolo.

Sono ammessi tassi negativi: l'arrotondamento al centesimo più vicino risolve le parità verso più infinito, per esempio -1,5 centesimi diventa -1 centesimo. Per i tassi non negativi coincide con il consueto arrotondamento con metà verso l'alto.

Gli anticipi dello stesso mese vengono sommati. Ogni riga distingue importo richiesto, effettivo e non utilizzato. Il riepilogo comprende anche gli anticipi richiesti per mesi successivi all'estinzione tra quelli non utilizzati; tali mesi non generano righe. Le somme fuori intervallo sollevano `Invalid_argument`; per contratto, i prodotti intermedi capitale per tasso devono rientrare in `int64`.

## Esempio

Capitale 1200 euro, durata 4 mesi, tasso annuale 12% nel primo mese e 24% nei successivi; anticipo di 300 euro nel primo mese. La quota capitale iniziale è 300 euro. L'eseguibile stampa:

```text
Mantieni_quota (importi in centesimi)
mese;iniziale;tasso_pb;interessi;quota;richiesto;effettivo;non_utilizzato;pagamento;finale
1;120000;1200;1200;30000;30000;30000;0;61200;60000
2;60000;2400;1200;30000;0;0;0;31200;30000
3;30000;2400;600;30000;0;0;0;30600;0
interessi_totali=3000;capitale_rimborsato=120000;mese_estinzione=3;anticipi_non_utilizzati_totali=0

Ricalcola_quota (importi in centesimi)
mese;iniziale;tasso_pb;interessi;quota;richiesto;effettivo;non_utilizzato;pagamento;finale
1;120000;1200;1200;30000;30000;30000;0;61200;60000
2;60000;2400;1200;20000;0;0;0;21200;40000
3;40000;2400;800;20000;0;0;0;20800;20000
4;20000;2400;400;20000;0;0;0;20400;0
interessi_totali=3600;capitale_rimborsato=120000;mese_estinzione=4;anticipi_non_utilizzati_totali=0
```

Con `Mantieni_quota` il prestito si estingue al terzo mese con 30 euro di interessi. Con `Ricalcola_quota` la quota scende a 200 euro dal secondo mese e il prestito si estingue al quarto mese con 36 euro di interessi.
