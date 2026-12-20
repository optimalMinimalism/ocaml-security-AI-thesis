# Documentazione degli esperimenti

Questa directory contiene note e risultati per categoria, task e configurazione,
separatamente dagli strumenti e dagli output grezzi della pipeline in `analysis/`.

```text
documentation/<categoria>/<task-id>/
├── config-a.md
├── config-b.md
└── comparison.md
```

Ogni nota riporta batch, prompt, modello, reasoning effort, agente, data, hash dei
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
