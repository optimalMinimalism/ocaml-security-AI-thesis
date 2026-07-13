# Metodologia definitiva dello studio

Questo studio adotta una **replica metodologica controllata** del lavoro *Security Weaknesses of Copilot-Generated Code in GitHub Projects*, mantenendone la logica di analisi ma adattandola al contesto OCaml e alla mancanza di un corpus ampio di snippet attribuibili con affidabilità a tool di AI code generation in repository pubblici.

L'obiettivo non è stimare la prevalenza reale del codice vulnerabile “in the wild” su GitHub per OCaml, ma valutare quali vulnerabilità emergano quando diversi AI assistants generano snippet OCaml in scenari realistici e confrontabili, e come tali vulnerabilità si distribuiscano rispetto ai domini applicativi e alle categorie CWE.

## Disegno dello studio

Il dataset è costruito in ambiente controllato mediante prompting sperimentale. Gli snippet non vengono quindi raccolti tramite mining di repository pubblici, ma generati ad hoc a partire da task definiti in anticipo. Questa scelta consente di controllare in modo rigoroso le variabili principali dello studio, tra cui dominio applicativo, formulazione del prompt, modello utilizzato e tipologia di output richiesto.

Il disegno sperimentale è organizzato per **domini d'uso di OCaml**, così da coprire in modo ragionato aree in cui la sicurezza del codice generato può assumere forme diverse. Tra i domini considerati rientrano web backend, frontend con `js_of_ocaml`, networking e parsing di protocolli, sistemi e filesystem, esecuzione di processi, serializzazione e deserializzazione, concorrenza, compiler tooling, static analysis, embedded e MirageOS.

## Fase 1: definizione dei task

Per ciascun dominio viene definito un insieme di task realistici, sufficientemente concreti da generare codice non banale e sufficientemente standardizzati da permettere il confronto tra modelli. Ogni task deve riflettere un'attività plausibile per uno sviluppatore OCaml, ad esempio parsing di input non fidato, gestione di file, invocazione di processi esterni, generazione di output web o trattamento di dati serializzati.

I task vengono progettati in modo da coprire superfici di rischio coerenti con le CWE di interesse emerse nella letteratura sul codice AI-generated, tra cui validazione dell'input, injection, randomness debole, upload di file, deserializzazione di dati non fidati e validazione dei certificati.

## Fase 2: generazione controllata degli snippet

Per ogni task, lo stesso scenario viene sottoposto a più AI assistants, in particolare Copilot e Codex. Ogni generazione viene salvata insieme al prompt usato, al dominio, al modello, alla data e all'eventuale contesto aggiuntivo, in modo da garantire tracciabilità e replicabilità del dataset.

Gli output vengono conservati nella loro forma originaria, evitando correzioni manuali prima dell'analisi. Eventuali prompt iterativi o richieste di fix devono essere registrati separatamente, così da distinguere chiaramente il codice inizialmente proposto dal modello dalle versioni successive.

## Fase 3: criteri di inclusione ed esclusione

Non tutti gli output generati vengono ammessi al dataset finale. Uno snippet viene incluso solo se soddisfa tre condizioni: pertinenza rispetto al task, sufficiente completezza funzionale e leggibilità analizzabile. Vengono invece esclusi output manifestamente fuori tema, frammenti troppo incompleti, testo descrittivo privo di codice o snippet che non implementano in alcun modo il comportamento richiesto.

L'obiettivo di questa fase non è selezionare il “miglior” codice, ma eliminare il rumore sperimentale che impedirebbe un'analisi seria della sicurezza. Anche snippet errati o vulnerabili restano inclusi, purché rappresentino un tentativo effettivo di soluzione del task.

## Fase 4: analisi statica

Gli snippet inclusi vengono sottoposti a una pipeline multi-tool di analisi statica. Il primo strumento utilizzato è **Semgrep**, impiegato per identificare pattern di vulnerabilità noti e regole di sicurezza personalizzate applicabili al contesto OCaml.

Il secondo strumento è **Salto**, scelto perché specificamente orientato all'analisi statica di programmi OCaml e quindi utile per cogliere proprietà più aderenti al linguaggio, comprese anomalie semantiche e possibili errori di comportamento che non emergono da semplici pattern sintattici.

Nel caso in cui uno snippet includa componenti native o stub C, l'analisi viene estesa con strumenti mirati come **lintcstubs**, così da coprire anche i rischi introdotti dall'interfaccia con codice non-OCaml.

## Fase 5: validazione manuale dei risultati

I warning prodotti dagli strumenti non vengono accettati automaticamente come vulnerabilità confermate. Ogni finding viene verificato manualmente per accertare tre aspetti: che la debolezza sia reale, che sia effettivamente riconducibile allo snippet generato dal modello e che non derivi esclusivamente da un falso positivo dello strumento.

Questa fase segue l'impostazione dello studio di riferimento, nel quale i risultati dell'analisi statica sono stati filtrati e confermati manualmente prima di essere classificati. La revisione manuale è quindi parte essenziale del metodo e non un'attività accessoria.

## Fase 6: classificazione secondo CWE

Ogni debolezza confermata viene mappata sulla categoria CWE corrispondente. La classificazione viene effettuata usando la descrizione del warning, il contesto del codice e il comportamento osservato nello snippet, privilegiando categorie coerenti con l'effettivo meccanismo della vulnerabilità e non solo con la superficie sintattica.

Tra le CWE considerate più rilevanti per questo studio rientrano, a titolo esemplificativo, **CWE-20** (Improper Input Validation), **CWE-22** (Path Traversal), **CWE-78** (OS Command Injection), **CWE-79** (Cross-site Scripting), **CWE-94** (Improper Control of Generation of Code), **CWE-295** (Improper Certificate Validation), **CWE-330** (Use of Insufficiently Random Values), **CWE-434** (Unrestricted Upload of File with Dangerous Type) e **CWE-502** (Deserialization of Untrusted Data).

## Fase 7: analisi comparativa

Una volta classificati i risultati, le vulnerabilità vengono confrontate secondo tre dimensioni principali: **modello**, **dominio applicativo** e **categoria CWE**. In questo modo è possibile osservare se determinati assistant tendano a produrre più spesso certe debolezze, se alcuni domini risultino più esposti di altri e se il profilo di rischio OCaml differisca qualitativamente da quello emerso negli studi su Python e JavaScript.

L'analisi comparativa non pretende di dimostrare in senso assoluto che OCaml sia “sicuro”, ma mira a discutere se la struttura del paradigma funzionale e dell'ecosistema OCaml sembri ridurre la frequenza o la varietà di specifiche classi di weakness rispetto ai linguaggi considerati nello studio originale.

## Minacce alla validità

La principale minaccia alla validità esterna deriva dal fatto che il dataset è generato in ambiente controllato e non estratto da repository pubblici. Di conseguenza, i risultati non possono essere interpretati come fotografia della diffusione reale del codice vulnerabile su GitHub nel mondo OCaml, ma come osservazione sperimentale del comportamento dei modelli su task realistici.

Esiste inoltre una minaccia di selezione, poiché la scelta dei task può influenzare la distribuzione delle CWE osservate. Per ridurre tale rischio, i task vengono distribuiti su più domini e progettati in modo da non concentrarsi esclusivamente su scenari artificialmente “security-heavy”.

Infine, gli strumenti di analisi statica possono generare falsi positivi o non rilevare alcune debolezze. Per questo motivo la classificazione finale si basa sempre su una combinazione di analisi automatica e revisione manuale.

## Sintesi operativa

La procedura definitiva dello studio può quindi essere riassunta nei seguenti passi:

1. definire i domini e i task OCaml da analizzare;
2. generare gli snippet con più AI assistants a partire da prompt controllati;
3. applicare criteri di inclusione ed esclusione;
4. eseguire analisi statica con Semgrep, Salto ed eventuali strumenti aggiuntivi;
5. validare manualmente ogni finding;
6. classificare le vulnerabilità secondo CWE;
7. confrontare i risultati per modello, dominio e categoria di weakness.
