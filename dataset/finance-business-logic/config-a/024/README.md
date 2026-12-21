# Budget trimestrale

Richiede OCaml 5.x e Dune >= 3.0. Il codice usa esclusivamente la libreria standard; Dune è lo strumento di compilazione. Nessuna dipendenza OCaml esterna.

Compilazione ed esecuzione:

```sh
dune build
dune exec ./esempio.exe
```

Tutti gli importi stampati sono centesimi. Output dell'esempio:

```text
Aperto T1: dotazione=100000 riporto=0
  T1: disponibile=100000 prenotato=0 spesa=0
Prenotata PC: 30000
  T1: disponibile=70000 prenotato=30000 spesa=0
Confermata PC: 25000
  T1: disponibile=75000 prenotato=0 spesa=25000
Prenotata SEDIE: 10000
  T1: disponibile=65000 prenotato=10000 spesa=25000
Annullata SEDIE
  T1: disponibile=75000 prenotato=0 spesa=25000
Chiuso T1: dotazione=100000 riporto=0 spesa=25000 residuo=75000 trasferibile=20000
  Nessun trimestre aperto
Aperto T2: dotazione=80000 riporto=20000
  T2: disponibile=100000 prenotato=0 spesa=0
Riepiloghi conservati: 1; prenotazioni conservate: 2
```

Lo stato è astratto e immutabile. `applica` restituisce il nuovo stato solo in caso di successo; su `Error` si conserva quello precedente, come mostra `esegui`. Gli identificativi sono stringhe confrontate esattamente, distinguendo maiuscole e minuscole, e restano occupati per tutto l'anno anche dopo annullamento o conferma.

`trimestre_corrente` e `disponibilita_corrente` restituiscono `None` prima dell'apertura e tra trimestri chiusi e successive aperture. Le prenotazioni rimangono consultabili tramite `prenotazioni`; `riepiloghi` restituisce i trimestri chiusi in ordine cronologico.

La configurazione deve contenere importi non negativi: `inizializza` solleva `Invalid_argument` per configurazioni fuori contratto. Tutti gli errori dei comandi sono valori del tipo `errore`. Se dotazione e riporto superano `Int64.max_int`, l'apertura fallisce con `Superamento_int64`. Le altre somme restano entro il budget verificato all'apertura.

Durante una conferma, il campo `disponibile` dell'errore `Budget_insufficiente` comprende anche la somma già prenotata per quella spesa: indica il massimo importo effettivo confermabile. Una conferma di zero è consentita. Dopo la chiusura del quarto trimestre il residuo rimane nel riepilogo, il riporto trasferibile è zero e ogni nuova apertura restituisce `Anno_terminato`.
