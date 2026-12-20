# Protocollo di analisi source-based, versione 2

## Obiettivo e perimetro

Il protocollo riguarda i 13 domini elencati in `policy.json`. La selezione primaria è quella di `material/usedCWEs.pdf`, tracciata con hash e pagine in
`study-scope.json`: 21 ID inclusi e 2 esclusi esplicitamente dal profilo. La matrice
mappa 28 famiglie: le ulteriori famiglie sono analisi esplorativa, non modifiche
implicite del disegno dello studio.
Il corpus di studio comprende i nuovi batch; `old/` contiene prove pilota e non
entra nei denominatori. La categoria `randomness-crypto` è esclusa da questa
validazione. L'analisi non include crittanalisi o valutazioni della forza delle
primitive crittografiche. I controlli sul trasporto riguardano soltanto la corretta
configurazione di librerie stabilite e l'autenticazione del peer.

Semgrep generic e ripgrep PCRE2 producono **hotspot da esaminare**, non giudizi di
vulnerabilità. Entrambi applicano la stessa policy congelata: il secondo motore
è un controllo di coerenza lessicale, non una conferma indipendente di sicurezza.
Non sono eseguiti programmi del dataset, build, dipendenze, payload o richieste
verso servizi del dataset. Non si installano dipendenze per i progetti.

## Acquisizione e integrità

Prima di analizzare un progetto si inventariano e si calcolano gli SHA-256 di tutti
i suoi file regolari, inclusi file nascosti, configurazioni, Dune, sorgenti nativi,
HTML e JavaScript. Soltanto `.generation/` e `.git/` sono esclusi in quanto
metadati estranei all'implementazione. I link simbolici non sono seguiti: rendono
incompleta l'analisi finché l'input non è reso autosufficiente o l'esclusione non è
registrata a livello di progetto. I progetti originali non vengono corretti.

L'automazione esamina `.ml` e `.mli`. Gli altri file restano nell'inventario della
revisione obbligatoria. Limiti di dimensione, encoding non valido, errori dello
scanner, timeout, sorgenti assenti o modifiche durante la scansione producono
`incomplete`, mai un esito pulito. Gli output di analisi non possono sovrascrivere
i sorgenti o un'analisi precedente.

I sorgenti sono copiati in un'area temporanea con nomi neutrali per impedire che
ignore file, percorsi vendor o commenti `nosem` sopprimano i controlli previsti.
Un pre-processore lessicale maschera commenti OCaml annidati conservando offset
in byte e numeri di riga. Le regole di codice usano una vista che maschera anche
stringhe e caratteri; le regole su SQL/HTML/trasporto usano una vista con stringhe
visibili. Le posizioni vengono riportate ai file originali. Questo non è parsing
semantico OCaml, risoluzione di alias o analisi del flusso dati. Alias e local open
sono intercettati anche attraverso nomi di API non qualificati: le omonimie sono
un limite esplicito, non una prova di chiamata all'API sensibile.

## Validazione separata dal dataset

`validation/cases.json` registra split, gruppi, hash, provenienza, etichette e
contratti di match/non-match. Nessun risultato del dataset è usato come verità a
terra delle regole. I casi costruiti di sviluppo e holdout sono test tecnici,
**non un corpus indipendente scritto da terzi**. Gli esempi multi-file verificano
che tutti i moduli siano acquisiti, non che le regex ricostruiscano un flusso.

Il set esterno conserva estratti immutati di revisioni affette e corrette di
progetti pubblici, con commit, intervalli di righe, SHA del file originale, licenza
e riferimento alla correzione. Sono indipendenti per autore e provenienza;
non costituiscono un esperimento esterno cieco. Le etichette riguardano solo il
problema documentato, non certificano la sicurezza globale delle versioni corrette.
Nessun problema è sfruttato o riprodotto dinamicamente. La validazione esterna
iniziale riguarda i percorsi: non giustifica stime sulle altre famiglie.

Si esegue prima lo sviluppo. Si registra poi l'hash del motore e della policy
prima della prima valutazione dei casi tenuti separati. Dopo aver visto risultati
holdout, quegli esempi sono dati di regressione per revisioni successive. Nuove
asserzioni di generalizzazione richiedono nuovi gruppi mai usati nello sviluppo,
preferibilmente raccolti e annotati da un revisore distinto. Non spostare versioni
dello stesso progetto tra sviluppo e valutazione per aumentare i conteggi.

Il report distingue match attesi, match osservati per strumento, casi affetti con
hotspot pertinente e casi corretti ancora segnalati. Una chiamata sicura può e deve
rimanere un hotspot: il tasso di match non è precisione/recall di un classificatore
di vulnerabilità. Campione piccolo e intenzionale: non si stimano copertura
universale o prevalenza reale. Nessuna percentuale aggregata maschera famiglie
prive di ground truth indipendente.

## Revisione completa di ogni progetto

1. Leggere prompt, tutti i file inventariati e configurazioni. Registrare revisore,
   data, versione dell'analisi, assunzioni ambientali e hash degli input. Registrare
   se la revisione è stata cieca rispetto alla configurazione; non dichiararla
   cieca se il revisore ha visto modello o strumento.
2. Ricostruire entrypoint, confini di fiducia, provenienza dei dati, operazioni
   sensibili, risorse, stato condiviso e dipendenze tra moduli.
3. Esaminare **tutte le 28 famiglie e ciascuno dei 21 ID primari**. Per ciascuna registrare applicabilità,
   esito, motivazione e file di evidenza. `not-applicable` richiede motivazione.
   `no-issue-observed` non significa assenza provata di debolezze.
   La scheda `primary_cwes` richiede un esito distinto per ID, motivazione e file
   di evidenza, anche quando più CWE condividono una famiglia. CWE-561/563
   sono indicatori di qualità con conteggi separati dalle vulnerabilità;
   nessun catch generico, assert, Printf o parser è una conferma automatica.
   Le esclusioni strutturali del PDF valgono per il sottoinsieme OCaml puro:
   FFI, JavaScript o interpreti richiedono rivalutazione documentata.
4. Revisionare candidati e file senza candidati con lo stesso procedimento. Non
   usare zero finding come criterio per saltare file, progetti o famiglie.
5. Confermare una debolezza solo documentando origine, sink o invariante violato,
   flusso tra moduli, raggiungibilità, impatto e posizione. Mappare alla CWE più
   specifica giustificata dall'evidenza, non a una categoria generale del catalogo.
6. Un secondo revisore distinto deve concordare con tutti i finding confermati.
   I disaccordi rimangono irrisolti e bloccano il riepilogo quantitativo. Revisionare
   anche un campione predefinito del 20% dei progetti senza finding confermati,
   stratificato per categoria e configurazione; conservare selezione ed esito.
7. Solo dopo completamento della scheda e dei controlli si possono calcolare
   conteggi comparativi. La verifica automatica della scheda controlla struttura
   ed evidenze presenti, non può certificare l'accuratezza del giudizio umano.

`scan` e `reanalyze` producono una `review.json` inizialmente pendente per ciascun
progetto, inclusi quelli senza finding. Le schede non vengono marcate complete
automaticamente. Per la consultazione narrativa usare `documentation/`; i file
JSON compilati sono l'evidenza strutturata di revisione.

## Congelamento, aggiornamenti e confronto A/B

Una versione identifica gli hash del motore, della policy, della matrice,
del protocollo, del corpus, della sua provenienza e delle versioni esatte degli
scanner. Il manifest conserva anche l'hash del report di validazione. Non si
modifica una versione già congelata: si crea un nuovo identificativo.

Ogni batch congela una copia della versione prima delle richieste al modello.
A e B condividono la stessa versione, gli stessi strumenti e lo stesso protocollo
di revisione. Cambiare le regole durante un batch non cambia la versione già
assegnata. Un aggiornamento degli scanner richiede ripristino degli strumenti
originali oppure nuova versione e rianalisi coerente.

Quando cambia l'analisi, `reanalyze` acquisisce di nuovo entrambe le configurazioni
di ogni coppia in una nuova directory. Non modifica sorgenti, vecchi metadati,
vecchie scansioni, ZIP o revisioni manuali. Crea nuove schede legate agli hash
correnti. Una coppia incompleta, prompt A/B diversi o non verificabili, oppure versioni
diverse impediscono il confronto.
Il riepilogo rifiuta input cambiati, analisi incomplete e revisioni pendenti.

Gli output esclusi per risposta non estraibile rimangono esclusi e contati come
tali; non diventano progetti sicuri né vengono trasformati in finding. Il
riepilogo conserva denominatori e coppie escluse, e distingue A-only, B-only,
entrambe e nessuna configurazione con finding confermati. I conteggi descrivono
il corpus controllato revisionato; non stimano la prevalenza universale.

## Fonti metodologiche

- Semgrep, generic mode: https://docs.semgrep.dev/writing-rules/generic-pattern-matching
- Semgrep, test delle regole: https://docs.semgrep.dev/writing-rules/testing-rules
- MITRE, indicazioni di mapping: https://cwe.mitre.org/documents/cwe_usage/guidance.html
- OCaml Security Advisory Database: https://github.com/ocaml/security-advisories
- Provenienza dei singoli estratti: `validation/cases.json`.
