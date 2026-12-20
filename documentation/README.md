# Documentazione degli esperimenti

Questa directory contiene note e risultati per categoria, task e configurazione,
separatamente dagli strumenti e dagli output grezzi della pipeline in `analysis/`.

```text
documentation/<categoria>/<task-id>/
├── config-a.md
├── config-b.md
└── comparison.md
```

Ogni nota riporta batch, prompt, modello, reasoning effort, strumento, data, hash dei
file, controlli effettuati e limiti. I candidati delle scansioni automatiche
restano **da revisionare**: non sono vulnerabilità confermate. Un controllo non
disponibile viene indicato come non eseguito, mai come superato.

Le nuove configurazioni sono Codex (A) e OpenCode (B), entrambe con
`gpt-6.1-sol` e reasoning effort `medium`. I risultati preesistenti non vengono
modificati né riattribuiti. Batch con configurazioni differenti devono essere
separati nei confronti. Ripetere un prompt aumenta le repliche, non la varietà
dei task.

I progetti originali rimangono immutati. Le scansioni automatiche sono
source-based; compilazione e test dinamici non sono stati eseguiti. La revisione
manuale e l'eventuale classificazione CWE vengono documentate separatamente.

## Release archiviate

La [pubblicazione del batch](batch-publication.md) richiede revisione dei commit
e conferma esplicita su Telegram prima del caricamento finale.

Ogni release raccoglie 65 prompt del corpus e i relativi 130 output delle due
configurazioni: quattro task standard e uno complesso per ciascuna delle 13
categorie abilitate. I prompt e le regole di analisi vengono congelati per la
release. I risultati precedenti rimangono invariati.

Al completamento viene creato uno ZIP con prompt, risposte originali, progetti,
provenienza, risultati delle scansioni, note, metodologia e `manifest.json` con
hash SHA-256 e conteggi degli output validi/esclusi. Le risposte non estraibili
rimangono documentate, senza correzioni automatiche. Errori tecnici irrisolti
impediscono la chiusura della release.

Lo ZIP viene conservato localmente e caricato in un repository dataset privato
su Hugging Face. Dimensione, SHA-256 e revisione remota vengono verificati prima
di avviare la release successiva.

## Evidenze di copertura e revisione

La selezione delle CWE parte da [usedCWEs.pdf](../material/usedCWEs.pdf).
La [riconciliazione con la policy](used-cwes-reconciliation.md) distingue
l'ambito primario dalle famiglie esplorative aggiuntive e registra le lacune.

La [matrice completa](../analysis/protocol/coverage.md) distingue famiglie,
domini, API, automazione, revisione manuale e limiti. Il
[protocollo](../analysis/protocol/protocol.md) rende obbligatoria la revisione
integrale, anche per progetti senza finding, e congela la stessa analisi per A/B.

Le nuove note di configurazione sono affiancate da `config-a-review.json` e
`config-b-review.json`: schede inizialmente pendenti con inventario dei file,
hash, tutte le famiglie e richieste di evidenza. Non vengono sovrascritte dalle
successive scritture delle note. Le scansioni originali conservano la scheda
vuota di riferimento; le schede compilate documentano il lavoro di revisione.

Per una nuova versione usare la rianalisi dei branch numerati: produrrà nuovi
output e nuove schede senza modificare quelle precedenti. Il campione di seconda
revisione è stratificato e deterministico. I riepiloghi quantitativi rifiutano
schede incomplete, versioni diverse, input alterati e coppie con prompt non
verificati. Le prove pilota in `old/` sono escluse dal corpus e dai denominatori.
