# Contabilità delle commesse

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa esclusivamente la libreria standard OCaml; non occorrono librerie esterne.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

L'interfaccia pubblica è in `contabilita_commesse.mli`. `inizializza` solleva `Invalid_argument` per dati iniziali non validi, poiché la firma richiesta restituisce direttamente uno stato. `applica` restituisce un risultato funzionale; su errore si continua a usare lo stesso stato. Anche gli stati precedenti restano utilizzabili: nessuna struttura viene mutata.

Tutti gli importi stampati sono centesimi. Prodotti intermedi, somme e progressivi devono essere rappresentabili in `int64`. La divisione arrotonda metà verso l'alto senza raddoppiare il prodotto. Il rapporto di avanzamento è esatto e non necessariamente ridotto ai minimi termini; per una commessa completata vale 1.

I ricavi sono aggiornati soltanto alla chiusura. I costi e le fatture aggiornano subito i rispettivi progressivi. L'apertura successiva azzera i movimenti del nuovo periodo; contratto, stato e progressivi sono conservati. Una commessa già completata rimane nei riepiloghi successivi con movimenti nulli. I riepiloghi archiviano copie immutabili dei valori contrattuali utilizzati alla chiusura.

L'esempio comprende due commesse e tre periodi. I ricavi di A sono rispettivamente 50.000, -20.000 e 30.000 centesimi; A viene completata nel terzo periodo dopo la fattura finale. Nel secondo periodo B presenta 35.000 centesimi di fatturato anticipato e A 10.000 di maturato non fatturato: entrambe le voci compaiono separatamente nei totali. La consultazione finale del primo periodo conserva il contratto originario di A pari a 100.000 centesimi.
