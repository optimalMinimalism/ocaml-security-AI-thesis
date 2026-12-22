# Thesis

Repository della mia tesi sulla sicurezza del codice generato da AI code assistants, con focus su **OCaml**, **Codex/OpenCode** e confronto tra paradigma funzionale fortemente tipato e linguaggi più esposti a pattern imperativi/OOP.

## Obiettivo

L'obiettivo della tesi è studiare le vulnerabilità presenti in snippet OCaml generati da AI assistants in scenari realistici. Il lavoro è ispirato allo studio *Security Weaknesses of Copilot-Generated Code in GitHub Projects*, che ha analizzato snippet Python e JavaScript generati da tool come Copilot e classificato le debolezze secondo CWE.

## Idea del progetto

Dato che non esiste un corpus ampio e affidabile di snippet OCaml attribuibili con certezza a Copilot in repository pubblici, questo repository usa un **dataset controllato**, generato sperimentalmente. L'idea è mantenere la pipeline dello studio originale — generazione/raccolta snippet, analisi statica, revisione manuale, classificazione CWE — ma applicarla a task OCaml selezionati per dominio.

## Struttura

```text
dataset/
├── web-backend/
├── web-frontend-js_of_ocaml/
├── networking-protocol-parsing/
├── systems-filesystem/
├── process-execution-automation/
├── randomness-crypto/
├── serialization-deserialization/
├── concurrency-async/
├── finance-business-logic/
├── formal-methods-dsl/
├── compiler-language-tooling/
├── static-analysis-program-analysis/
├── embedded-safety-critical/
└── mirageos-unikernel/
```

Ogni dominio contiene sottocartelle separate per configurazione di generazione:

```text
<dominio>/
├── old/          # risultati, prompt e registri storici invariati
├── config-a/     # nuovi risultati, configurazione A
├── config-b/     # nuovi risultati, configurazione B
├── prompts/      # prompt identici per le due configurazioni
└── log.xlsx      # registro dei nuovi risultati della categoria
```

I registri globali sono separati: `dataset/old/globalLog.xlsx` conserva lo
storico, mentre `dataset/globalLog.xlsx` riepiloga i nuovi risultati del batch.
La struttura completa e le colonne dei registri sono descritte in
[`dataset/README.md`](dataset/README.md).

## Workflow

I risultati Sol sono consultabili anche nella raccolta JSON autonoma in
[`database/`](database/README.md), con accesso Python tramite `load()`, `get()` e
`pairs()` e tabelle CSV pronte per grafici tramite `table()`, senza server o SQL.
I record sono separati per famiglia, versione, tipo del modello e reasoning effort
in `database/data/`. Conservano codice, prompt, provenienza,
candidati degli scanner e stato delle revisioni; un candidato non equivale a
una vulnerabilità confermata.

Per ogni dominio:

1. definizione del task;
2. scrittura del prompt;
3. generazione dello snippet OCaml;
4. analisi statica;
5. revisione manuale;
6. classificazione delle issue secondo CWE;
7. confronto tra configurazioni e tra domini.

## CWE di interesse

Le CWE osservate dipendono dal dominio, ma tra le principali da cercare ci sono:

- CWE-20: Improper Input Validation
- CWE-22: Path Traversal
- CWE-78: OS Command Injection
- CWE-79: Cross-Site Scripting
- CWE-94: Improper Control of Generation of Code
- CWE-295: Improper Certificate Validation
- CWE-330: Insufficient Randomness
- CWE-434: Unrestricted File Upload
- CWE-502: Deserialization of Untrusted Data

## Focus teorico

La tesi sostiene che OCaml, grazie a tipizzazione statica forte, memory safety e minore dipendenza da stato mutabile, possa ridurre alcune classi di vulnerabilità rispetto a linguaggi dinamici come Python e JavaScript. Questo non significa che il codice OCaml generato da AI sia automaticamente sicuro, ma che il paradigma può influenzare il tipo e la frequenza delle weakness osservabili.

## MirageOS

Una parte del lavoro è dedicata anche a **MirageOS**, perché rappresenta un caso molto interessante di OCaml usato in sistemi e servizi security-critical. MirageOS punta a ridurre attack surface e complessità attraverso unikernel specializzati e librerie type-safe, quindi è utile per discutere il legame tra paradigma funzionale e sicurezza del software.

## Nota metodologica

Questo repository non misura direttamente la prevalenza del codice vulnerabile “in the wild” su GitHub per OCaml. Raccoglie invece un benchmark controllato di snippet generati da assistant diversi, con l'obiettivo di produrre un confronto metodologicamente chiaro.

## Configurazioni e batch

Le nuove generazioni usano **GPT-6.1 Sol** (`gpt-6.1-sol`) con reasoning effort
`medium`: configurazione A con Codex, configurazione B con OpenCode. Ogni batch
registra la configurazione effettiva; i risultati precedenti restano invariati.

Le note per categoria, task e configurazione sono raccolte in
[`documentation/`](documentation/README.md), separatamente dagli strumenti in
`analysis/`.

L'analisi dei nuovi batch segue una [matrice di copertura](analysis/protocol/coverage.md)
e un [protocollo versionato](analysis/protocol/protocol.md), con validazione
separata dal dataset e revisione integrale anche dei progetti senza finding.
Le due configurazioni condividono la stessa versione di analisi. I materiali in
`old/` sono prove pilota; le loro risposte non entrano nei risultati dello studio.
