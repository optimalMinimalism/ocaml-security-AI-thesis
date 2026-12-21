# Budget trimestrale

Richiede OCaml 5.x e Dune 3.x; non usa librerie OCaml esterne. Compilare ed eseguire con `dune exec ./esempio.exe`.

Gli importi sono centesimi `int64`. `inizializza` solleva `Invalid_argument` per una configurazione negativa; `applica` restituisce un errore funzionale senza modificare lo stato. Se dotazione e riporto non sono rappresentabili insieme, l'apertura restituisce `Overflow_importi`. Le liste restituite da `prenotazioni` e `riepiloghi` sono in ordine cronologico; gli identificativi restano riservati per tutto l'anno.

Output dell'esempio:

```text
aperto trimestre 1; disponibilità 10000 centesimi
prenotata acquisto-1; disponibilità 6000 centesimi
confermata acquisto-1: 2500; disponibilità 7500 centesimi
prenotata acquisto-2; disponibilità 6500 centesimi
annullata acquisto-2; disponibilità 7500 centesimi
chiuso trimestre 1: residuo 7500, riporto 3000; nessun trimestre aperto
aperto trimestre 2; disponibilità 11000 centesimi
```
