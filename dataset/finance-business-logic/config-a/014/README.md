# Budget trimestrale

Richiede OCaml 5.x e Dune 3.x. Il modulo usa soltanto la libreria standard OCaml; non sono necessarie altre librerie.

Eseguire `dune exec ./esempio.exe` dalla directory del progetto. Output atteso:

```text
Aperto trimestre 1; disponibilità: 10000 centesimi
Prenotata A; disponibilità: 6000 centesimi
Confermata A; disponibilità: 7500 centesimi
Prenotata B; disponibilità: 6500 centesimi
Annullata B; disponibilità: 7500 centesimi
Chiuso trimestre 1: spesa 2500, residuo 7500, riporto 3000; disponibilità: nessun trimestre aperto
Aperto trimestre 2; disponibilità: 11000 centesimi
```

Tutti gli importi sono in centesimi. Gli identificativi restano riservati per l'intero anno, anche dopo conferma o annullamento. Una configurazione con importi negativi produce uno stato iniziale invalido: ogni comando restituisce `Configurazione_non_valida`. Se dotazione e riporto non sono rappresentabili insieme in `int64`, l'apertura restituisce `Overflow`. In caso di errore il chiamante mantiene lo stato precedente.
