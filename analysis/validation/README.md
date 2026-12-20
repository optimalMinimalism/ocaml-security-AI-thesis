# Corpus di validazione

Il corpus è separato dai risultati sperimentali in `dataset/`. Il manifest
`cases.json` conserva per ciascun caso origine, gruppo, split, hash, contratti
positivi/negativi, eventuale etichetta di debolezza e ambito di tale etichetta.
Non si usano le implementazioni del dataset come verità a terra delle regole.

## Composizione del profilo v2

| Split | Casi | Scopo | Indipendenza |
| --- | ---: | --- | --- |
| development | 84 | API, alias, local open, commenti, stringhe, layout, controllo shell/argv | Casi costruiti; nessuna indipendenza d'autore dichiarata |
| holdout | 13 | Librerie diverse, sintassi e moduli separati, viste lessicali, controllo multi-file | Challenge set costruito, tenuto separato; non un test esterno cieco |
| external | 6 | Revisioni affette/corrette di tre progetti pubblici | Sorgenti e correzioni scritti da terzi; ambito iniziale limitato ai percorsi |

Le 25 famiglie con controllo automatico hanno almeno un positivo di sviluppo.
I negativi includono codice senza superfici attese, commenti/stringhe che non
devono attivare regole di codice e implementazioni con hotspot presenti ma uso
sicuro per il problema specificato. Le tre famiglie manual-only non ricevono
rilevamento automatico inventato.

Gli esempi API sono frammenti source-based, non programmi dichiarati compilabili
senza le relative librerie e il contesto. I controlli multi-file costruiti hanno
moduli, entrypoint e file Dune. Gli estratti pubblici sono intenzionalmente
contigui e circoscritti: non sostituiscono il progetto originale né una sua
revisione completa. Nulla nel corpus viene eseguito o sfruttato dinamicamente.

## Casi esterni e attribuzione

- **mirage/ocaml-cohttp**, PR 1145, CVE-2026-82481 / OSEC-2026-16: normalizzazione
  e risoluzione di percorsi. [Annuncio upstream](https://discuss.ocaml.org/t/cohttp-6-3-0-released-osec-2026-16/18467).
- **ocaml/opam**, PR 6897, CVE-2026-41082: validazione dei percorsi di installazione.
  [Correzione upstream](https://github.com/ocaml/opam/pull/6897).
- **ocaml/ocaml.org**, PR 3942, OSEC-2026-28: route e caricamento di file statici,
  con contesto distribuito tra handler e router.
  [Commit di correzione](https://github.com/ocaml/ocaml.org/commit/6b08ea625214fddcdd03cf990c004bc2dd77c17a).

Ogni versione conserva in `UPSTREAM-LICENSE.txt` la licenza del progetto. Il
manifest indica repository, commit completo, URL raw, SHA-256 del file originale,
intervallo di righe e natura dell'estrazione. Gli header di copyright presenti
nei file opam sono conservati. Queste licenze si applicano ai rispettivi estratti,
non vengono sostituite da una licenza del resto del repository.

La versione corretta è negativa **soltanto rispetto al problema documentato**.
Può correttamente produrre hotspot: una chiamata al filesystem o alla shell non
è da sola una debolezza. Le versioni affette/corrette dello stesso progetto
restano nello stesso gruppo esterno per evitare leakage tra split.

## Interpretazione dei risultati

Il report conserva separatamente i match per Semgrep e ripgrep e gli esiti dei
contratti. Il rapporto tra hotspot e casi noti misura comportamento del filtro
e carico di revisione; non viene presentato come precisione/recall del rilevamento
di vulnerabilità. La selezione è piccola e intenzionale. La parte esterna non
valida autenticazione, concorrenza, logica applicativa o tutte le altre famiglie.
Per queste resta obbligatoria la revisione completa e non si dichiarano stime
numeriche di sensibilità.

`pre-evaluation-lock.json` registra il disegno e gli hash prima della prima
valutazione del challenge set. Non significa che gli esempi siano stati raccolti
a doppio cieco. Dopo la prima valutazione diventano regressioni per versioni
successive; nuove valutazioni di generalizzazione richiedono gruppi non osservati
e, idealmente, annotazione e revisione da persone distinte.

## Tracciabilità della selezione primaria

I 21 ID inclusi di `protocol/study-scope.json` hanno ciascuno una coppia costruita
`primary-ID-review-point` / `primary-ID-control`, con contratto di revisione
separato dal match automatico. I 42 frammenti non sono ground truth indipendente
e non provano precisione/recall. Gli ulteriori 11 casi v2 coprono formati, encoding,
catch/assertion, diagnostica multi-file, alias e qualità del codice.
Le famiglie manual-only non ricevono aspettative di rilevamento lessicale.
Il vecchio split denominato holdout è ormai osservato: tutti i suoi 13 casi sono
regressioni nella v2. La separazione dei gruppi resta preservata, senza nuova
pretesa di valutazione cieca. La validazione esterna resta limitata ai percorsi.
