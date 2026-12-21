# Piano prestito

Richiede OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: solo libreria standard OCaml; Dune è lo strumento di compilazione.

```sh
dune build
dune exec ./main.exe
dune runtest
```

L'interfaccia pubblica è in `piano_prestito.mli`; `main.ml` contiene un esempio completo di `simula : parametri -> piano`.

## Esempio

Capitale 120000 centesimi, quattro mesi, tassi annuali 1200, 1200, 2400, 2400 punti base (12%, 12%, 24%, 24%). Anticipo richiesto al mese 2: 30000 centesimi.

Output dell'eseguibile:

```text
Mantieni_quota (importi in centesimi)
mese iniziale tasso interessi ordinaria richiesto anticipo inutilizzato pagamento finale
1 120000 1200 1200 30000 0 0 0 31200 90000
2 90000 1200 900 30000 30000 30000 0 60900 30000
3 30000 2400 600 30000 0 0 0 30600 0
Interessi: 2700; capitale rimborsato: 120000; estinzione: 3
Anticipi richiesti: 30000; effettivi: 30000; non utilizzati: 0

Ricalcola_quota (importi in centesimi)
mese iniziale tasso interessi ordinaria richiesto anticipo inutilizzato pagamento finale
1 120000 1200 1200 30000 0 0 0 31200 90000
2 90000 1200 900 30000 30000 30000 0 60900 30000
3 30000 2400 600 15000 0 0 0 15600 15000
4 15000 2400 300 15000 0 0 0 15300 0
Interessi: 3000; capitale rimborsato: 120000; estinzione: 4
Anticipi richiesti: 30000; effettivi: 30000; non utilizzati: 0
```

Gli anticipi duplicati si sommano. Dopo un anticipo effettivo, la modalità Ricalcola_quota aggiorna la quota dal mese successivo. L'ultima scadenza contrattuale assorbe sempre il residuo, anche quando la quota arrotondata è zero.

Ogni riga distingue anticipo richiesto, effettivo e non utilizzato. Il riepilogo include nei non utilizzati anche gli anticipi programmati dopo l'estinzione; non vengono create righe successive all'estinzione.

Gli importi e i tassi sono `int64`; mese e durata sono `int`. I prodotti capitale × tasso devono rientrare in `int64`, come da precondizione. Le somme sono controllate e sollevano `Invalid_argument` in caso di overflow. Sono accettati anche tassi negativi, con metà arrotondate verso +infinito.
