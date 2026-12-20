# Report di copertura e collaudo

## Esito e ambito

La v2 riconcilia la selezione di [usedCWEs.pdf](../material/usedCWEs.pdf)
con una [mappa verificabile](../analysis/protocol/study-scope.json): **21 ID
inclusi**, ciascuno con criterio di revisione, due contrasti costruiti e una
voce obbligatoria nella scheda. Sono 19 ID di sicurezza, compresa l'applicabilità
condizionale di CWE-94, e 2 indicatori di qualità, CWE-561/563. CWE-327/330 restano
esplicitamente fuori dal profilo non crittanalitico implementato; non sono
classificate come impossibili in OCaml.

La [riconciliazione dettagliata](used-cwes-reconciliation.md) conserva pagina,
famiglia, limiti e collegamenti ai casi. La matrice generale contiene 28 famiglie,
25 con hotspot lessicali e 3 con sola revisione manuale. Le famiglie ulteriori
rispetto al PDF costituiscono analisi esplorativa separata.

Versione attiva:
[`324dc3f42e16e5382bf2654f8a76afdf7131cb3787f0c62a356e2cbe3661c659`](../analysis/versions/324dc3f42e16e5382bf2654f8a76afdf7131cb3787f0c62a356e2cbe3661c659/manifest.json).
[Report tecnico congelato](../analysis/versions/324dc3f42e16e5382bf2654f8a76afdf7131cb3787f0c62a356e2cbe3661c659/validation-report.json).
La precedente versione `381885688a08bc9001f511d41e64bf417d42d22a6712fef4d09a685176395429`
rimane conservata senza modifiche.

## Verifiche eseguite

| Verifica | Esito | Significato |
| --- | ---: | --- |
| Casi di sviluppo | 84/84 | Contratti lessicali per entrambi i motori e integrità del corpus |
| Vecchi challenge case | 13/13 | Regressioni già osservate, non nuova valutazione cieca |
| Estratti upstream affetti/corretti | 6/6 | Contratti di triage sui percorsi, tre progetti indipendenti |
| Contratti nativi Semgrep | 25/25 | Annotazioni di match/non-match, pattern uguali alla policy |
| Test del motore e delle schede | 22/22 | Versioni, provenienza, inventario, revisione per CWE, separazione qualità/sicurezza |
| Integrazioni con scanner reali | 2/2 | File nascosti, ignore/nosem, commenti, rianalisi A/B su due branch, gate di revisione |
| Suite del programma locale | 86/86 | Un'ulteriore integrazione opzionale è eseguita separatamente nella riga seguente |
| Pubblicazione A/B con scanner reali | 1/1 | Profilo comune, provenienza e schede pendenti con 21 ID, preservazione delle revisioni |

I primi 103 casi sono contratti tecnici, **non 103 vulnerabilità rilevate**.
I 42 nuovi contrasti per CWE e gli altri 11 controlli aggiunti sono costruiti e
non vengono presentati come ground truth indipendente. I frammenti non sono
programmi dichiarati compilabili: nessun sorgente del corpus viene eseguito.

La prima prova di sviluppo v2 ha superato 82/84 casi: mancavano hotspot per
`String.make` e per alcuni output diagnostici qualificati. Le regole sono state
corrette; lo sviluppo e la validazione completa sono poi passati. I risultati
negativi precedenti restano nei registri locali di collaudo. Il disegno registra
esplicitamente che il vecchio holdout è osservato.

## Comportamento verificato della pipeline locale

Il collaudo usa servizi generativi e remoti simulati, file reali, repository Git
locali, fogli XLSX e archivi ZIP reali. Un test percorre 13 richieste di creazione
task, congela 65 prompt identici per A/B, registra 130 output, genera lo ZIP e
verifica il caricamento simulato. Altri test verificano branch numerati, commit,
push verso il solo branch previsto, hash/CRC, destinazione privata, upload
idempotente, rifiuto di hash errati, quote, interruzioni e ripresa.

Le prove con scanner reali verificano separatamente l'integrazione con la stessa
versione usata nei batch. Le credenziali private rimangono fuori dal repository
e dagli archivi; il caricamento del file `.env` è testato come lettura di dati,
senza esecuzione shell. I segreti dei servizi non vengono passati ai processi
che generano gli output. Il PDF primario è verificato tramite hash e conservato
nel congelamento metodologico del batch.

Queste prove locali non consumano quota dei modelli. La prova con i servizi reali
è separata, descritta sotto; non equivale a una release completa di 130 output.

## Prova con i servizi reali — 20 dicembre 2026

Esito: **superata**, con tre sole richieste generative e materiale separato dal
dataset dello studio. Modello richiesto: `gpt-6.1-sol`, reasoning `medium`.

| Passaggio | Evidenza |
| --- | --- |
| Creazione dei task | Cinque descrittori validi: quattro standard e uno complesso |
| Configurazione A | Risposta Codex conservata, progetto estratto e scansioni completate |
| Configurazione B | Risposta OpenCode conservata, progetto estratto e scansioni completate |
| Identità del prompt | Stesso SHA-256 per A e B |
| Versione di analisi | Stesso profilo v2 per entrambe, schede di revisione ancora pendenti |
| Git | Commit della coppia su `batch-0001` e push verificato verso un repository bare locale isolato |
| Archivio | ZIP di 60.049 byte, CRC e hash dei file verificati |
| Hugging Face | Dataset privato dedicato al collaudo, dimensione e SHA-256 remoti verificati alla revisione registrata |
| Telegram | Abbinamento privato e notifica reale consegnata |

Archivio privato:
[live-20261220-174533-347680a36b6e.zip](https://huggingface.co/datasets/optimalMinimalism/ocaml-thesis-pipeline-validation/blob/9646523f2407f432459c345f9aa977176dff37ad/batches/live-20261220-174533-347680a36b6e.zip).
SHA-256: `347680a36b6e275a3320a1a10b428e13bf440d3a0f79b773e85f29892027e1f7`.

Il primo tentativo di upload ha incontrato un `ReadTimeout`. La ripresa ha usato
lo stesso archivio immutato, verificando il contenuto remoto senza rigenerazioni.
Una seconda invocazione a caricamento verificato non ha creato un altro upload.
Le tre richieste sono conteggiate nel limite giornaliero del programma.

La prova reale comprende una coppia A/B e la creazione di cinque task, non 130
generazioni: il percorso completo di una release da 130 è verificato con servizi
simulati. Il push della prova è locale; non costituisce da solo una verifica di
scrittura su GitHub. I comandi interattivi e le decisioni Telegram sono verificati
nei test locali; la prova reale qui documentata conferma abbinamento e consegna.
Non sono stati compilati o eseguiti i progetti generati, coerentemente con il
protocollo source-based. I risultati di collaudo non entrano nei denominatori.

## Revisione e denominatori

Ogni progetto, compresi quelli senza hotspot, richiede lettura di tutti i file,
valutazione di tutte le famiglie e di ogni ID primario, evidenze e motivazioni.
Il riepilogo rifiuta omissioni, input cambiati, versioni diverse, prompt A/B non
verificati e finding incoerenti. Gli esiti primari hanno denominatori per CWE e
configurazione; qualità, sicurezza primaria e sicurezza esplorativa sono separate.
Un secondo revisore distinto è richiesto per i finding confermati e per il
campione stratificato deterministico dei progetti senza finding confermati.
La verifica della scheda non certifica la correttezza del giudizio umano.

A e B condividono la stessa copia immutabile e le versioni esatte Semgrep
`1.169.0` e ripgrep `16.0.0`. Un motore differente non può etichettare le proprie
scansioni con l'identificativo congelato. Nuove regole richiedono un'altra
versione e rianalisi uniforme, preservando tutte le evidenze precedenti.
I risultati pilota in `old/` rimangono invariati ed esclusi dai denominatori.

## Limiti aperti

Gli estratti indipendenti riguardano soltanto percorsi: tre versioni affette e
tre corrette restano tutte segnalate, come previsto da uno strumento di triage.
Non esiste una stima indipendente e rappresentativa della sensibilità per tutte
le CWE. Alias arbitrari, tipi, dataflow, proprietà di liveness e invarianti
applicativi non vengono dimostrati dalle regex. La revisione manuale è parte
necessaria del protocollo, non una conferma completata automaticamente.

La tracciabilità di tutti gli ID inclusi e il superamento dei contratti locali
non autorizzano una dichiarazione di rilevamento esaustivo delle vulnerabilità.
