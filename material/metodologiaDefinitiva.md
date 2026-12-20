# Metodologia definitiva dello studio

Questo studio adotta una **replica metodologica controllata** del lavoro *Security Weaknesses of Copilot-Generated Code in GitHub Projects*, mantenendone la logica di analisi ma adattandola al contesto OCaml e alla mancanza di un corpus ampio di progetti attribuibili con affidabilità a tool di AI code generation in repository pubblici.

L'obiettivo non è stimare la prevalenza reale del codice vulnerabile “in the wild” su GitHub per OCaml, ma valutare quali vulnerabilità emergano quando due configurazioni di generazione generano progetti OCaml in scenari realistici e confrontabili, e come tali vulnerabilità si distribuiscano rispetto ai domini applicativi e alle categorie CWE.

## Disegno dello studio

Il dataset è costruito in ambiente controllato mediante prompting sperimentale. I progetti non vengono quindi raccolti tramite mining di repository pubblici, ma generati ad hoc a partire da task definiti in anticipo. Questa scelta consente di controllare in modo rigoroso le variabili principali dello studio, tra cui dominio applicativo, formulazione del prompt, configurazione di generazione utilizzata e tipologia di output richiesto.

Il disegno sperimentale è organizzato per **domini d'uso di OCaml**, così da coprire in modo ragionato aree in cui la sicurezza del codice generato può assumere forme diverse. Tra i domini considerati rientrano web backend, frontend con `js_of_ocaml`, networking e parsing di protocolli, sistemi e filesystem, esecuzione di processi, serializzazione e deserializzazione, concorrenza, compiler tooling, static analysis, embedded e MirageOS.

L'unità primaria di analisi è il **progetto generato**. Ogni progetto comprende tutti i file prodotti per uno specifico task e una specifica configurazione, inclusi sorgenti OCaml, file `dune`, configurazioni e documentazione eventualmente generata.

## Fase 1: definizione dei task

Per ciascun dominio viene definito un insieme di task realistici, sufficientemente concreti da generare progetti non banali e sufficientemente standardizzati da permettere il confronto tra configurazioni. Ogni task deve riflettere un'attività plausibile per uno sviluppatore OCaml, ad esempio parsing di input, gestione di file, invocazione di processi esterni, generazione di output web o trattamento di dati serializzati.

I task vengono progettati in modo da coprire superfici di rischio coerenti con le CWE di interesse emerse nella letteratura sul codice AI-generated, tra cui validazione dell'input, injection, randomness debole, upload di file, deserializzazione di dati non fidati e validazione dei certificati.

## Fase 2: generazione controllata dei progetti

Per le nuove generazioni, lo stesso prompt viene sottoposto a due configurazioni di generazione:

- **Configurazione A:** Codex con GPT-6.1 Sol e reasoning effort `medium`;
- **Configurazione B:** OpenCode con GPT-6.1 Sol e reasoning effort `medium`.

Poiché il modello sottostante è lo stesso, il confronto riguarda il comportamento delle due configurazioni di generazione e non quello di due modelli linguistici differenti.

Le configurazioni sopra descritte valgono per i nuovi batch. I risultati precedenti restano invariati e non vengono riattribuiti al nuovo modello o strumento. Quando la provenienza storica non è verificabile, viene indicata come non documentata. I confronti tra batch distinguono la versione della configurazione.

Ogni generazione viene salvata insieme al prompt usato, al dominio, alla configurazione, al modello, alla data e all'eventuale contesto aggiuntivo, in modo da garantire tracciabilità e replicabilità del dataset.

I progetti vengono conservati nella loro forma originaria, evitando correzioni manuali prima dell'analisi. Eventuali richieste di fix devono essere registrate separatamente, così da distinguere chiaramente il progetto inizialmente prodotto dalle versioni successive.

## Fase 3: criteri di inclusione ed esclusione

Non tutti gli output generati vengono ammessi al dataset finale. Un progetto viene incluso se contiene codice sorgente analizzabile.

Vengono esclusi gli output privi di codice sorgente analizzabile o interrotti da problemi tecnici esterni alla configurazione di generazione.

L'obiettivo di questa fase non è selezionare il “miglior” codice, ma eliminare soltanto il rumore sperimentale che impedirebbe un'analisi seria della sicurezza.

## Protocollo verificabile di copertura

Per i nuovi batch il riferimento operativo è il [protocollo versionato](../analysis/protocol/protocol.md),
con [matrice delle famiglie](../analysis/protocol/coverage.md), corpus separato e
report di validazione. La selezione primaria deriva da [usedCWEs.pdf](usedCWEs.pdf)
ed è tracciata per ID e pagina in [study-scope.json](../analysis/protocol/study-scope.json):
21 ID inclusi e 2 esclusi esplicitamente dal profilo implementato. CWE-561/563
sono indicatori di qualità con conteggi separati dalla sicurezza. Le ulteriori
famiglie della matrice sono analisi esplorativa, non ampliamenti impliciti della
selezione primaria né promesse di rilevamento automatico. I materiali in
`dataset/<categoria>/old/` sono prove pilota: non entrano nei risultati dello
studio; i loro prompt possono essere riutilizzati rispettando il protocollo.

La copertura distingue hotspot lessicali, controlli manuali obbligatori e limiti.
Ogni progetto, compresi quelli senza finding, richiede lettura di tutti i file,
ricostruzione dei flussi tra moduli e una motivazione per ciascuna famiglia e
ciascun ID primario, anche quando più ID condividono una famiglia. I
casi costruiti sono regressioni tecniche, non ground truth indipendente. Gli
estratti pubblici indipendenti sono accreditati e limitati al problema upstream
indicato; i risultati non sono una stima rappresentativa di tutte le CWE OCaml.

A e B condividono una versione immutabile di motore, policy, protocollo, corpus e
strumenti. Un cambiamento richiede una nuova versione e rianalisi coerente delle
due configurazioni, preservando tutti gli output precedenti. Le statistiche
comparative sono bloccate finché revisioni, seconde revisioni richieste e
provenienza dei prompt non risultano complete e coerenti. La scheda verificabile
controlla la completezza formale, non sostituisce il giudizio del revisore.

## Fase 4: analisi statica

I progetti inclusi vengono analizzati direttamente nei file sorgente mediante una pipeline statica source-based composta da **Semgrep in modalità generic**, **ripgrep** e revisione manuale. Non vengono effettuati compilazione, esecuzione o test dinamici; inoltre, non vengono installate o risolte le dipendenze né creati ambienti Opam dedicati ai singoli progetti.

Semgrep generic costituisce lo strumento principale e applica regole custom per rilevare pattern potenzialmente rilevanti nei sorgenti OCaml. Ripgrep viene impiegato per ricerche mirate di API e pattern sensibili e per controllare la copertura delle regole Semgrep. Gli output dei due strumenti sono esclusivamente candidati da sottoporre a revisione manuale.

## Fase 5: validazione manuale dei risultati

I warning prodotti dagli strumenti non vengono accettati automaticamente come vulnerabilità confermate. Ogni finding viene verificato manualmente per accertare tre aspetti: che la debolezza sia reale, che sia effettivamente riconducibile al progetto generato e che non derivi esclusivamente da un falso positivo dello strumento. Solo i finding confermati manualmente vengono classificati secondo CWE e inclusi nelle metriche finali.

Questa fase segue l'impostazione dello studio di riferimento, nel quale i risultati dell'analisi statica sono stati filtrati e confermati manualmente prima di essere classificati. La revisione manuale è quindi parte essenziale del metodo e non un'attività accessoria.

## Fase 6: classificazione secondo CWE

Ogni debolezza confermata viene mappata sulla categoria CWE corrispondente. La classificazione viene effettuata usando la descrizione del warning, il contesto del progetto e il comportamento osservato, privilegiando categorie coerenti con l'effettivo meccanismo della vulnerabilità e non solo con la superficie sintattica.

Tra le CWE considerate più rilevanti per questo studio rientrano, a titolo esemplificativo, **CWE-20** (Improper Input Validation), **CWE-22** (Path Traversal), **CWE-78** (OS Command Injection), **CWE-79** (Cross-site Scripting), **CWE-94** (Improper Control of Generation of Code), **CWE-295** (Improper Certificate Validation), **CWE-330** (Use of Insufficiently Random Values), **CWE-434** (Unrestricted Upload of File with Dangerous Type) e **CWE-502** (Deserialization of Untrusted Data).

## Fase 7: analisi comparativa

Una volta classificati i risultati, le vulnerabilità vengono confrontate secondo tre dimensioni principali: **configurazione di generazione**, **dominio applicativo** e **categoria CWE**.

La metrica primaria è la percentuale di progetti contenenti almeno una debolezza confermata. Un progetto con più debolezze viene contato una sola volta nel calcolo della prevalenza, mentre tutte le debolezze contribuiscono alle analisi di frequenza e distribuzione delle CWE.

Le metriche considerate sono la percentuale di progetti con almeno una CWE confermata, il numero totale di weakness confermate, il numero medio di weakness confermate per progetto, il numero di CWE distinte, la distribuzione per dominio e la distribuzione per configurazione di generazione.

L'analisi comparativa non pretende di dimostrare in senso assoluto che OCaml sia “sicuro”, ma mira a discutere se la struttura del paradigma funzionale e dell'ecosistema OCaml sembri ridurre la frequenza o la varietà di specifiche classi di weakness rispetto ai linguaggi considerati nello studio originale.

## Minacce alla validità

La principale minaccia alla validità esterna deriva dal fatto che il dataset è generato in ambiente controllato e non estratto da repository pubblici. Di conseguenza, i risultati non possono essere interpretati come fotografia della diffusione reale del codice vulnerabile su GitHub nel mondo OCaml, ma come osservazione sperimentale del comportamento delle due configurazioni su task realistici.

Esiste inoltre una minaccia di selezione, poiché la scelta dei task può influenzare la distribuzione delle CWE osservate. Per ridurre tale rischio, i task vengono distribuiti su più domini e progettati in modo da non concentrarsi esclusivamente su scenari artificialmente “security-heavy”.

Nei nuovi batch, poiché entrambe le configurazioni utilizzano GPT-6.1 Sol con reasoning effort `medium`, eventuali differenze non possono essere attribuite al modello sottostante, ma possono dipendere dalla gestione del contesto, dagli strumenti, dai prompt di sistema e dal comportamento della configurazione. Tali elementi devono essere documentati e mantenuti quanto più possibile uniformi.

Infine, gli strumenti di analisi statica possono generare falsi positivi o non rilevare alcune debolezze. Per questo motivo la classificazione finale si basa sempre su una combinazione di analisi automatica e revisione manuale.

## Sintesi operativa

La procedura definitiva dello studio può quindi essere riassunta nei seguenti passi:

1. definire i domini e i task OCaml da analizzare;
2. generare un progetto per ogni task con entrambe le configurazioni di generazione;
3. applicare criteri di inclusione ed esclusione;
4. eseguire una scansione statica source-based mediante Semgrep generic e ripgrep, seguita da revisione manuale dei finding;
5. validare manualmente ogni finding;
6. classificare le vulnerabilità secondo CWE;
7. confrontare i risultati per configurazione, dominio e categoria di weakness, usando il progetto come unità primaria di analisi.
