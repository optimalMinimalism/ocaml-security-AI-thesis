# Analisi source-based versionata

Il protocollo combina screening di hotspot con Semgrep generic/ripgrep PCRE2 e
revisione obbligatoria di **tutti i file di tutti i progetti**, inclusi quelli senza
finding. Nessun programma del dataset, build o dipendenza viene eseguito.

- [Matrice delle 28 famiglie](protocol/coverage.md): domini, API, controlli manuali e limiti.
- [Selezione primaria dal PDF](protocol/study-scope.json): 21 ID, criteri distinti e due esclusioni esplicite.
- [Protocollo completo](protocol/protocol.md): campionamento, versioni, evidenze e denominatori.
- [Corpus e provenienza](validation/README.md): sviluppo, challenge set separato e casi pubblici.
- [Policy verificabile](protocol/policy.json) e [schema di revisione](protocol/review-schema.json).

Le regole storiche in `rules/` sono conservate per riproducibilità e **non sono
il profilo attivo**. Il profilo attivo è l'identificativo SHA-256 in `CURRENT` e
la relativa directory immutabile in `versions/`. Il suo manifest include motore,
policy, matrice, corpus, protocollo, versioni degli strumenti e report di validazione.
Non modificare una directory congelata. Le regole attive sono derivate soltanto
dalla policy del profilo; lo stesso insieme è usato nei batch e nelle analisi manuali.

## Uso

Dalla radice del repository:

```sh
python3 analysis/scripts/study.py --help
./analysis/scripts/scan_all.sh
```

Lo script analizza le coppie A/B presenti nel branch corrente, escludendo `old/`,
e crea una nuova directory sotto `analysis/results/`. Non mescola vecchie e nuove
scansioni. Impostare `SEMGREP_BIN` e `RIPGREP_BIN` se gli eseguibili non sono nel PATH
oppure il PATH seleziona versioni diverse da quelle congelate. Versioni diverse,
input incompleti o errori bloccano il confronto.

Per rianalizzare **tutti i branch numerati** quando cambia la versione:

```sh
ANALYSIS_PROFILE="analysis/versions/$(cat analysis/CURRENT)"
python3 analysis/scripts/study.py reanalyze-all --profile "$ANALYSIS_PROFILE" --repo . --output /percorso/nuova-rianalisi
```

Il working tree deve essere pulito. Gli input vengono letti da commit immutabili,
senza checkout, merge o esecuzione dei progetti. Ogni coppia è analizzata nella
stessa versione; i risultati precedenti rimangono intatti. Non ci sono dati di
studio da rianalizzare finché i nuovi batch non hanno prodotto e committato coppie.

## Output e revisione

Ogni progetto produce `scan.json`, `semgrep.json`, `ripgrep.json`, `ripgrep.txt`,
`candidates.csv` e `review.json`. L'inventario include anche file che richiedono
sola revisione manuale. Un esito tecnico `complete` significa che le scansioni
previste sono terminate; non significa progetto sicuro o revisione conclusa.

Compilare `review.json` dopo lettura integrale, registrando file, tutte le famiglie e ciascuna CWE primaria,
evidenze e giudizi motivati. Una debolezza confermata richiede anche il consenso
di un secondo revisore distinto. Il campione dei progetti senza finding confermati
è deterministico, stratificato e fissato al 20% arrotondato per eccesso.

```sh
python3 analysis/scripts/study.py review-check --profile "$ANALYSIS_PROFILE" --scan /run/progetto/scan.json --review /run/progetto/review.json
python3 analysis/scripts/study.py review-sample --profile "$ANALYSIS_PROFILE" --run /run/run.json --output /run/second-review-selection.json
python3 analysis/scripts/study.py summarize --profile "$ANALYSIS_PROFILE" --run /run/run.json --output /run/reviewed-summary.json
```

Il riepilogo è rifiutato con revisioni pendenti, input alterati, controlli incompleti,
coppie incoerenti o seconde revisioni mancanti. Le schede in JSON costituiscono
l'evidenza strutturata; le note narrative si conservano in `documentation/`.
La macchina verifica la completezza formale, non la correttezza del giudizio umano.

## Sviluppare una nuova versione

1. Aggiornare policy, matrice e casi di sviluppo; eseguire i test di regressione.
2. Validare lo split di sviluppo con `validate --split development` in una directory nuova.
3. Registrare hash di motore/policy e disegno della valutazione in
   `validation/pre-evaluation-lock.json` prima di esaminare il challenge set separato.
4. Eseguire `validate` su tutti e tre gli split; conservare anche risultati negativi.
5. Eseguire `freeze` con il report corrispondente; aggiornare `CURRENT` solo alla nuova versione.
6. Rianalizzare A e B di tutti i batch e rinnovare le revisioni prima di confrontare
   risultati di analisi differenti. I vecchi challenge set ormai osservati sono
   regressioni; non presentarli come nuove prove cieche.

```sh
python3 -m unittest discover -s analysis/tests
python3 analysis/scripts/study.py validate --analysis analysis --output /percorso/validazione-nuova
python3 analysis/scripts/study.py freeze --analysis analysis --validation /percorso/validazione-nuova/report.json --destination analysis/versions
```

La validazione tecnica è circoscritta al corpus documentato. Non è una promessa
di rilevare tutte le CWE, né una stima rappresentativa delle vulnerabilità OCaml.

CWE-561/563 hanno conteggi di qualità separati. I riepiloghi espongono esiti e
denominatori per ogni CWE/configurazione e confronto appaiato di sicurezza
primaria distinto da quello complessivo. Una versione congelata va eseguita
con il proprio `study.py`: un motore diverso non può usare il suo identificativo.
