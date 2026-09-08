# Pipeline di analisi statica source-based

Questa directory contiene la pipeline centralizzata per l'analisi statica dei
progetti OCaml presenti sotto `dataset/`. La pipeline legge esclusivamente i
file del dataset e non modifica i progetti generati, i prompt o i registri
Excel.

## Strumenti e flusso

La scansione automatica usa soltanto:

1. **Semgrep in modalità `generic`**, con regole custom organizzate per categoria;
2. **ripgrep**, per la ricerca mirata di API e pattern sensibili e per il controllo della copertura delle regole Semgrep;
3. **revisione manuale**, necessaria per ogni candidato.

Semgrep e ripgrep individuano soltanto candidati: non classificano
automaticamente una vulnerabilità come confermata. Una CWE viene conteggiata
soltanto dopo la conferma manuale. La mera presenza di un'API sensibile non
costituisce una vulnerabilità.

La pipeline è esclusivamente source-based. Non compila né esegue i progetti,
non svolge test dinamici, non risolve o installa dipendenze e non crea ambienti
Opam dedicati ai singoli progetti.

## Esempi di revisione

- `Random.int` usato per logica di gioco: non è necessariamente vulnerabile.
- `Random.int` usato per token o nonce: possibile CWE-330/CWE-338, da verificare.
- `Unix.execvp` con comando e `argv` separati: non è automaticamente CWE-78.
- `/bin/sh -c` con input interpolato: possibile CWE-78, da verificare nel contesto.
- `Filename.concat` con input variabile: non è automaticamente CWE-22.
- `Marshal.from_channel`: richiede la verifica della provenienza dei dati.

## Installazione degli strumenti

Installare esclusivamente Semgrep e ripgrep, secondo il gestore disponibile:

```sh
python3 -m pip install semgrep
```

Su Debian/Ubuntu, ripgrep può essere installato con:

```sh
sudo apt install ripgrep
```

In alternativa, con Homebrew:

```sh
brew install ripgrep
```

## Esecuzione

Dalla root del progetto, la scansione completa si avvia con:

```sh
./analysis/scripts/scan_all.sh
```

Gli output vengono scritti in:

- `analysis/results/semgrep/findings.json`;
- `analysis/results/ripgrep/findings.txt`;
- `analysis/results/merged/candidates.csv`.

Il CSV normalizzato contiene `review_status = Da revisionare`, mentre
`cwe_candidate` e `review_notes` restano vuoti fino alla revisione manuale.
Quando lo stesso punto è segnalato da entrambi gli strumenti, le righe vengono
mantenute separatamente per conservare la provenienza del candidato.
