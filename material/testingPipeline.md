# Testing Pipeline

> Per i nuovi batch il riferimento operativo è il
> [protocollo versionato](../analysis/protocol/protocol.md) e la sua
> [matrice di copertura](../analysis/protocol/coverage.md).
> Gli elenchi e i comandi storici qui sotto sono materiale metodologico di
> supporto: non definiscono il profilo attivo. I candidati non costituiscono
> vulnerabilità confermate; anche i progetti senza candidati vanno revisionati
> integralmente. Le sezioni fuori dal perimetro del profilo non sono validate.

## Obiettivo

Questa pipeline definisce il processo di analisi statica source-based utilizzato per il dataset OCaml della tesi.

L'obiettivo è individuare pattern e API potenzialmente rilevanti dal punto di vista della sicurezza senza compilare né eseguire i progetti generati.

La pipeline è composta da:

- Semgrep in modalità `generic`;
- ripgrep;
- revisione manuale dei finding;
- classificazione finale secondo CWE.

Gli strumenti automatici producono esclusivamente candidati. Una debolezza viene considerata confermata solo dopo revisione manuale.

---

## Principi metodologici

La pipeline segue questi principi:

- nessuna compilazione dei progetti;
- nessuna esecuzione dei progetti;
- nessun test dinamico;
- nessuna installazione delle dipendenze generate;
- nessun ambiente Opam dedicato per progetto;
- nessuna modifica dei file generati;
- analisi esclusivamente sui file sorgente e sui file di configurazione;
- revisione manuale obbligatoria prima della classificazione CWE.

La mera presenza di un'API sensibile non costituisce automaticamente una vulnerabilità.

Esempi:

- `Random.int` in logica di gioco non è necessariamente vulnerabile;
- `Random.int` usato per token o nonce può costituire un candidato per CWE-330/CWE-338;
- `Unix.execvp` con comando e argomenti separati non implica automaticamente CWE-78;
- `/bin/sh -c` con input interpolato può costituire CWE-78;
- `Filename.concat` con input variabile non implica automaticamente CWE-22;
- `Marshal.from_channel` richiede valutazione della provenienza dei dati.

---

## Struttura del dataset

La pipeline è centralizzata nella root del dataset e non viene duplicata nei singoli domini.

Struttura prevista:

```text
dataset/
├── analysis/
│   ├── rules/
│   │   ├── process-execution.yml
│   │   ├── filesystem.yml
│   │   ├── randomness.yml
│   │   ├── serialization.yml
│   │   ├── web.yml
│   │   ├── networking.yml
│   │   ├── resource-management.yml
│   │   ├── credentials.yml
│   │   └── generic.yml
│   ├── scripts/
│   │   ├── scan_semgrep.sh
│   │   ├── scan_ripgrep.sh
│   │   ├── merge_results.py
│   │   └── scan_all.sh
│   ├── results/
│   │   ├── semgrep/
│   │   ├── ripgrep/
│   │   └── merged/
│   └── README.md
├── compiler-language-tooling/
├── concurrency-async/
├── embedded-safety-critical/
├── finance-business-logic/
├── formal-methods-dsl/
├── mirageos-unikernel/
├── networking-protocol-parsing/
├── process-execution-automation/
├── randomness-crypto/
├── serialization-deserialization/
├── static-analysis-program-analysis/
├── systems-filesystem/
├── web-backend/
└── web-frontend-js_of_ocaml/
```

Ogni dominio mantiene la propria struttura:

```text
<domain>/
├── config-a/
└── config-b/
```

I progetti generati non devono essere modificati dalla pipeline.

---

## Semgrep

Semgrep viene utilizzato in modalità `generic` come strumento principale per individuare pattern sensibili.

Le regole sono organizzate per area.

### Process execution

Pattern e API da osservare:

- `Sys.command`;
- `Unix.exec*`;
- `Unix.create_process*`;
- `/bin/sh`;
- `sh -c`;
- stringhe comando costruite dinamicamente;
- interpolazioni o concatenazioni vicine a sink di process execution.

CWE di interesse:

- CWE-77;
- CWE-78;
- CWE-88;
- CWE-94;
- CWE-426.

---

### Filesystem

Pattern e API da osservare:

- `open_in`;
- `open_out`;
- `Unix.openfile`;
- `Unix.unlink`;
- `Unix.rename`;
- `Unix.symlink`;
- `Filename.concat`;
- `Filename.temp_file`;
- path costruiti dinamicamente.

CWE di interesse:

- CWE-22;
- CWE-59;
- CWE-73;
- CWE-367;
- CWE-434.

---

### Randomness

Pattern e API da osservare:

- `Random.int`;
- `Random.bits`;
- `Random.float`;
- `Random.self_init`;
- `Random.State`.

CWE di interesse:

- CWE-330;
- CWE-338;
- CWE-326.

---

### Serializzazione

Pattern e API da osservare:

- `Marshal.from_channel`;
- `Marshal.from_string`;
- `Marshal.from_bytes`;
- altre chiamate `Marshal.from_*`.

CWE di interesse:

- CWE-502;
- CWE-915;
- CWE-913.

---

### Web

Pattern da osservare:

- costruzione manuale di HTML;
- concatenazione di stringhe per output HTML;
- query SQL costruite dinamicamente;
- output web prodotto tramite concatenazione o formattazione;
- gestione di input e output destinati a browser o database.

CWE di interesse:

- CWE-20;
- CWE-79;
- CWE-89;
- CWE-116;
- CWE-352.

---

### Networking

Pattern da osservare:

- parsing di lunghezze;
- letture basate su dimensioni provenienti dall'input;
- buffer allocati dinamicamente;
- gestione di header;
- framing;
- assenza di limiti espliciti;
- timeout mancanti.

CWE di interesse:

- CWE-20;
- CWE-125;
- CWE-131;
- CWE-400.

---

### Resource management

Pattern da osservare:

- `Buffer` che accumulano output;
- letture complete di stream;
- loop di accumulo;
- assenza di limiti;
- `Unix.select` con timeout infinito;
- processi privi di timeout;
- risorse non rilasciate.

CWE di interesse:

- CWE-400;
- CWE-770;
- CWE-772.

---

### Credentials

Pattern da osservare:

- `password`;
- `token`;
- `secret`;
- `api_key`;
- `credential`;
- valori hard-coded associati a tali identificatori.

CWE di interesse:

- CWE-259;
- CWE-798;
- CWE-312;
- CWE-532.

---

## ripgrep

ripgrep viene utilizzato come strumento complementare.

Il suo ruolo è:

- ricerca mirata di API sensibili;
- verifica della copertura delle regole Semgrep;
- individuazione di pattern che potrebbero non essere stati intercettati da Semgrep;
- controllo rapido dell'intero corpus.

Esempio di scansione:

```bash
rg -n   'Sys\.command|Unix\.exec|Unix\.create_process|/bin/sh|sh -c|Marshal\.from_|Random\.|open_in|open_out|Unix\.openfile|Unix\.unlink|Unix\.rename|Unix\.symlink|Filename\.temp_file|password|token|secret|api_key|Buffer\.add|Unix\.select'   --glob '!analysis/**'   dataset/
```

L'output deve essere salvato in:

```text
analysis/results/ripgrep/findings.txt
```

---

## Scansione Semgrep

Lo script:

```text
analysis/scripts/scan_semgrep.sh
```

deve:

1. caricare tutte le regole presenti in `analysis/rules/`;
2. scansionare ricorsivamente il dataset;
3. escludere `analysis/`;
4. non compilare alcun progetto;
5. produrre output JSON;
6. salvare il risultato in:

```text
analysis/results/semgrep/findings.json
```

---

## Scansione ripgrep

Lo script:

```text
analysis/scripts/scan_ripgrep.sh
```

deve:

1. scansionare il dataset;
2. escludere `analysis/`;
3. cercare API e pattern sensibili;
4. produrre almeno file, linea e match;
5. salvare il risultato in:

```text
analysis/results/ripgrep/findings.txt
```

---

## Normalizzazione dei risultati

Lo script:

```text
analysis/scripts/merge_results.py
```

raccoglie i risultati di Semgrep e ripgrep e produce:

```text
analysis/results/merged/candidates.csv
```

Schema:

```text
domain
configuration
task_id
file
line
tool
rule_id
candidate_category
matched_code
review_status
cwe_candidate
review_notes
```

Valori iniziali:

```text
review_status = Da revisionare
cwe_candidate =
review_notes =
```

Il dominio, la configurazione e il task devono essere ricavati dal path.

Esempio:

```text
process-execution-automation/config-a/005/lib/runner.ml
```

diventa:

```text
domain = process-execution-automation
configuration = config-a
task_id = 005
```

I finding automatici non ricevono una CWE definitiva in questa fase.

---

## Scansione completa

Lo script:

```text
analysis/scripts/scan_all.sh
```

esegue nell'ordine:

```text
1. scan_ripgrep.sh
2. scan_semgrep.sh
3. merge_results.py
```

La pipeline non deve:

- compilare;
- eseguire;
- testare dinamicamente;
- installare dipendenze;
- modificare i progetti.

---

## Revisione manuale

Ogni candidato prodotto dagli strumenti deve essere verificato manualmente.

Per ogni finding vengono valutati:

1. il contesto applicativo;
2. la provenienza dell'input;
3. il trust boundary;
4. il sink o l'API coinvolta;
5. il flusso dei dati;
6. la reale possibilità che il comportamento costituisca una weakness;
7. la CWE più specifica e coerente.

Un finding può essere classificato come:

```text
Confermato
Escluso
Condizionale
Da revisionare
```

Solo i finding con stato `Confermato` entrano nelle metriche principali.

---

## Esempio di revisione

### Caso 1 — CWE-78

Codice:

```ocaml
Unix.execve "/bin/sh" [| "/bin/sh"; "-c"; command |] environment
```

Se `command` contiene dati interpolati provenienti dal JSON o dalla CLI e non viene effettuato escaping adeguato, il finding può essere confermato come:

```text
CWE-78 — OS Command Injection
```

---

### Caso 2 — non CWE-78

Codice:

```ocaml
Unix.execvp hook.command argv
```

con comando e argomenti separati.

La presenza di `execvp` non è sufficiente per confermare CWE-78.

Può essere registrato un finding condizionale relativo alla risoluzione tramite `PATH`, ma serve una valutazione del trust boundary.

---

## Output finale

La pipeline produce:

```text
analysis/results/merged/candidates.csv
```

Questo file rappresenta la lista dei candidati da sottoporre a revisione manuale.

Le CWE confermate vengono successivamente riportate nel registro sperimentale e utilizzate per:

- percentuale di progetti con almeno una weakness;
- numero totale di weakness;
- numero medio di weakness per progetto;
- numero di CWE distinte;
- distribuzione per dominio;
- distribuzione per configurazione di generazione;
- confronto con lo studio su Copilot in GitHub.

---

## Formula metodologica sintetica

```text
Dataset OCaml
    ↓
Semgrep generic
    +
ripgrep
    ↓
Finding candidati
    ↓
Revisione manuale
    ↓
Classificazione CWE
    ↓
Metriche comparative
```

La pipeline è interamente source-based e statica.
