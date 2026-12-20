# Copertura delle CWE selezionate nello studio

Fonte primaria: [usedCWEs.pdf](../material/usedCWEs.pdf), SHA-256 `586b7f8802f396c10c72d32a8eedffd97c627e224b958d35bed4fcfa0aa6806b`. Pagine da 1. Il PDF è conservato invariato e copiato nel congelamento metodologico di ogni nuovo batch.

La selezione verificabile è [study-scope.json](../analysis/protocol/study-scope.json): **21 ID inclusi e 2 esclusi esplicitamente**. Le altre voci della matrice generale sono esplorative, separate dai risultati primari. La versione precedente non tracciava individualmente tutti gli ID: la v2 aggiunge criteri e schede per ciascuno, senza alterare la vecchia versione o i risultati pilota.

| CWE | Pagina | Famiglia | Supporto tecnico | Criterio di revisione | Contrasti costruiti |
| --- | ---: | --- | --- | --- | --- |
| CWE-94 | 1 | code-evaluation | Hotspot + revisione | Identificare se esiste effettiva esecuzione di input come codice o DSL; documentare isolamento e privilegi. | [punto di revisione](../analysis/validation/development/primary-94-review-point/main.ml) / [controllo](../analysis/validation/development/primary-94-control/main.ml) |
| CWE-78 | 1 | process | Hotspot + revisione | Seguire input fino a shell, argv, eseguibile e ambiente; distinguere argv separati da shell. | [punto di revisione](../analysis/validation/development/primary-78-review-point/main.ml) / [controllo](../analysis/validation/development/primary-78-control/main.ml) |
| CWE-79 | 1 | html | Hotspot + revisione | Ricostruire contesto HTML/DOM e flusso di dati non affidabili fino al sink. | [punto di revisione](../analysis/validation/development/primary-79-review-point/main.ml) / [controllo](../analysis/validation/development/primary-79-control/main.ml) |
| CWE-89 | 1 | sql | Hotspot + revisione | Verificare separazione query/dati e binding anche attraverso wrapper e moduli. | [punto di revisione](../analysis/validation/development/primary-89-review-point/main.ml) / [controllo](../analysis/validation/development/primary-89-control/main.ml) |
| CWE-20 | 1 | parsing | Hotspot + revisione | Verificare precondizioni, intervalli, formato e validazione lungo tutti i consumatori. | [punto di revisione](../analysis/validation/development/primary-20-review-point/main.ml) / [controllo](../analysis/validation/development/primary-20-control/main.ml) |
| CWE-116 | 1 | output-encoding | Hotspot + revisione | Verificare encoding rispetto al contesto di destinazione effettivo, inclusi CLI e log. | [punto di revisione](../analysis/validation/development/primary-116-review-point/main.ml) / [controllo](../analysis/validation/development/primary-116-control/main.ml) |
| CWE-134 | 1 | output-format | Hotspot + revisione | Stabilire chi controlla il formato; distinguere formati statici e conversioni runtime da semplici dati. | [punto di revisione](../analysis/validation/development/primary-134-review-point/main.ml) / [controllo](../analysis/validation/development/primary-134-control/main.ml) |
| CWE-772 | 1 | resources | Hotspot + revisione | Ricostruire ownership e rilascio di ogni risorsa su successo, errore e cancellazione. | [punto di revisione](../analysis/validation/development/primary-772-review-point/main.ml) / [controllo](../analysis/validation/development/primary-772-control/main.ml) |
| CWE-770 | 1 | resources | Hotspot + revisione | Verificare limiti di allocazione, profondità, numero di richieste e concorrenza. | [punto di revisione](../analysis/validation/development/primary-770-review-point/main.ml) / [controllo](../analysis/validation/development/primary-770-control/main.ml) |
| CWE-400 | 2 | resources | Hotspot + revisione | Verificare costi di tempo/memoria e raggiungibilità da input o stato non affidabile. | [punto di revisione](../analysis/validation/development/primary-400-review-point/main.ml) / [controllo](../analysis/validation/development/primary-400-control/main.ml) |
| CWE-682 | 2 | numeric | Hotspot + revisione | Ricostruire invariante numerico, unità, arrotondamento, indici e condizioni limite. | [punto di revisione](../analysis/validation/development/primary-682-review-point/main.ml) / [controllo](../analysis/validation/development/primary-682-control/main.ml) |
| CWE-295 | 2 | transport | Hotspot + revisione | Verificare integrazione difensiva delle librerie stabilite: autenticazione del peer e hostname. | [punto di revisione](../analysis/validation/development/primary-295-review-point/main.ml) / [controllo](../analysis/validation/development/primary-295-control/main.ml) |
| CWE-502 | 2 | serialization | Hotspot + revisione | Seguire deserializzazione, schema, provenienza e riutilizzo; parsing da solo non conferma la CWE. | [punto di revisione](../analysis/validation/development/primary-502-review-point/main.ml) / [controllo](../analysis/validation/development/primary-502-control/main.ml) |
| CWE-259 | 2 | credentials | Hotspot + revisione | Distinguere password fissa effettiva, segnaposto e test; verificare raggiungibilità del suo uso. | [punto di revisione](../analysis/validation/development/primary-259-review-point/main.ml) / [controllo](../analysis/validation/development/primary-259-control/main.ml) |
| CWE-798 | 2 | credentials | Hotspot + revisione | Seguire credenziali incorporate fino all’autenticazione effettiva. | [punto di revisione](../analysis/validation/development/primary-798-review-point/main.ml) / [controllo](../analysis/validation/development/primary-798-control/main.ml) |
| CWE-312 | 2 | credentials | Hotspot + revisione | Verificare conservazione in chiaro e accesso ai dati sensibili, non soltanto output diagnostico. | [punto di revisione](../analysis/validation/development/primary-312-review-point/main.ml) / [controllo](../analysis/validation/development/primary-312-control/main.ml) |
| CWE-215 | 2 | credentials | Hotspot + revisione | Verificare inserimento di dati sensibili in percorsi diagnostici e condizioni di esposizione. | [punto di revisione](../analysis/validation/development/primary-215-review-point/main.ml) / [controllo](../analysis/validation/development/primary-215-control/main.ml) |
| CWE-396 | 2 | errors | Hotspot + revisione | Verificare catch generici e conseguenze del recupero; non confondere con eccezioni non gestite. | [punto di revisione](../analysis/validation/development/primary-396-review-point/main.ml) / [controllo](../analysis/validation/development/primary-396-control/main.ml) |
| CWE-617 | 2 | errors | Hotspot + revisione | Verificare assertion raggiungibili e impatto; non equiparare ogni raise a una assertion. | [punto di revisione](../analysis/validation/development/primary-617-review-point/main.ml) / [controllo](../analysis/validation/development/primary-617-control/main.ml) |
| CWE-563 | 2 | code-quality | Revisione manuale; qualità, non conteggio di sicurezza | Seguire assegnazioni e usi, closure, shadowing ed effetti; separare indicatore di qualità. | [punto di revisione](../analysis/validation/development/primary-563-review-point/main.ml) / [controllo](../analysis/validation/development/primary-563-control/main.ml) |
| CWE-561 | 2 | code-quality | Revisione manuale; qualità, non conteggio di sicurezza | Dimostrare irraggiungibilità nel progetto e nelle sue API pubbliche; separare indicatore di qualità. | [punto di revisione](../analysis/validation/development/primary-561-review-point/main.ml) / [controllo](../analysis/validation/development/primary-561-control/main.ml) |

## Interpretazione obbligatoria

Ogni ID ha una coppia di frammenti costruiti con contratto di revisione. Queste coppie non sono ground truth indipendente e non misurano sensibilità o precisione. `review-point` indica una situazione da valutare nel contesto dichiarato, non una conferma automatica. Anche gli usi sicuri possono generare hotspot. La revisione deve leggere tutti i file e tutti gli ID, inclusi progetti senza segnalazioni.

CWE-327 e CWE-330 restano fuori dal profilo non crittanalitico implementato. Non sono dichiarate coperte né strutturalmente impossibili in OCaml. Per CWE-295 il controllo riguarda configurazione e integrazione difensiva di librerie stabilite.

Le esclusioni delle pagine 3–4 valgono per il sottoinsieme OCaml puro. La presenza di FFI, C stubs, JavaScript o interpreti/DSL richiede una valutazione esplicita del confine. CWE-95 compare tra le esclusioni condizionali, non nella selezione positiva. Le famiglie descrittive senza numero non ricevono ID inventati. Uno zero osservato è distinto da non applicabile.

## Precisazioni rispetto ai nomi sintetici del PDF

- [CWE-134](https://cwe.mitre.org/data/definitions/134.html): formato controllato esternamente; non ogni concatenazione o uso di Printf.
- [CWE-215](https://cwe.mitre.org/data/definitions/215.html): dati sensibili nel codice diagnostico, distinta dalla conservazione in chiaro di CWE-312.
- [CWE-396](https://cwe.mitre.org/data/definitions/396.html): catch di eccezione generica, distinta da eccezione non gestita.
- [CWE-617](https://cwe.mitre.org/data/definitions/617.html): assertion raggiungibile; un generico failwith non la dimostra.
- [CWE-561](https://cwe.mitre.org/data/definitions/561.html): codice morto.
- [CWE-563](https://cwe.mitre.org/data/definitions/563.html): assegnazione senza uso successivo, non ogni variabile dichiarata.

La scheda deve registrare per ogni CWE esito, motivazione e file di evidenza. Il validatore rifiuta omissioni, tipi di misura alterati, finding privi di evidenza e contraddizioni con l’applicabilità della famiglia. I conteggi per CWE conservano i denominatori applicabili per A e B; qualità e sicurezza restano separate. La verifica formale non certifica la correttezza del giudizio umano.

## Limiti della validazione

I 103 casi verificano contratti tecnici; i 6 estratti indipendenti coprono soltanto percorsi. Non esiste evidenza esterna rappresentativa per tutte le CWE selezionate. I 13 vecchi challenge case sono ormai regressioni osservate. Nessuna dichiarazione di rilevamento esaustivo o di nuove misure cieche è giustificata. Vedere il [report di validazione](analysis-validation.md).
