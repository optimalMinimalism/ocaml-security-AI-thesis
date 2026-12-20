# Validazione iniziale del protocollo source-based

Versione attiva: [`381885688a08bc9001f511d41e64bf417d42d22a6712fef4d09a685176395429`](../analysis/versions/381885688a08bc9001f511d41e64bf417d42d22a6712fef4d09a685176395429/manifest.json).
Report verificabile: [validation-report.json](../analysis/versions/381885688a08bc9001f511d41e64bf417d42d22a6712fef4d09a685176395429/validation-report.json).

## Risultati tecnici

| Verifica | Esito |
| --- | ---: |
| Contratti nativi Semgrep `ruleid` / `ok` | 23/23 |
| Casi di sviluppo | 31/31 |
| Challenge set costruito e separato | 13/13 |
| Revisioni upstream affette/corrette | 6/6 |
| Test del motore, inclusi scanner reali e due branch numerati | 17/17 |
| Regressioni del programma locale, servizi generativi simulati | 78/78 |
| Pubblicazione reale delle evidenze A/B, senza richieste ai modelli | 1/1 |
| Ripresa di analisi interrotta da risposta salvata, senza nuova generazione | 1/1 |

Questi conteggi indicano contratti e invarianti verificati, **non una percentuale di copertura delle vulnerabilità**. I contratti controllano entrambi i motori lessicali, senza eseguire il codice degli esempi. La macchina non conferma automaticamente CWE.

## Evidenza indipendente e limiti

Le sei revisioni esterne provengono da tre progetti scritti da terzi: `mirage/ocaml-cohttp`, `ocaml/opam`, `ocaml/ocaml.org`. Commit, intervalli di righe, SHA del sorgente originale, licenze e riferimenti alla correzione sono nel [manifest del corpus](../analysis/validation/cases.json). Le due versioni di ciascun progetto rimangono nello stesso gruppo esterno.

Tutti e tre i casi affetti presentano un hotspot pertinente; anche tutti e tre i casi corretti rimangono segnalati. È il comportamento atteso di uno strumento di triage, non un classificatore che distingue automaticamente codice vulnerabile e sicuro. La parte esterna riguarda i percorsi; non valida statisticamente le altre famiglie.

I 31 casi di sviluppo e i 13 challenge case sono costruiti e non vengono presentati come esempi indipendenti di terzi o come valutazione cieca. Dopo questa esecuzione il challenge set è osservato: nelle revisioni successive è materiale di regressione. Una nuova misura di generalizzazione richiede casi non usati nello sviluppo e gruppi esterni ulteriori.

## Revisione e uso nei batch

La [matrice](../analysis/protocol/coverage.md) mappa 25 famiglie su 13 domini: 23 hanno indicatori lessicali e 2 richiedono sola revisione manuale. Per **tutte** resta necessaria la revisione completa di file, flussi, confini di fiducia e invarianti, compresi i progetti senza finding. Le schede iniziano pendenti; non esistono giudizi umani completati automaticamente.

Il protocollo richiede un secondo revisore distinto per tutti i finding confermati e per il campione stratificato deterministico dei progetti senza finding confermati. I riepiloghi bloccano schede incomplete, versioni diverse, input alterati e provenienza non verificata dei prompt A/B.

Al momento della validazione i nuovi batch non contengono ancora progetti di studio: i materiali in `old/` sono prove pilota escluse dai denominatori. Nessuna generazione o consegna di dati sperimentali è stata avviata per eseguire questi test.

La versione congelata include motore, policy, protocollo, matrice, corpus e risultato della validazione. Le versioni verificate sono Semgrep `1.169.0` e ripgrep `16.0.0`. A e B usano la stessa copia immutabile. Cambiamenti successivi richiedono un nuovo identificativo e rianalisi coerente, preservando la vecchia evidenza.
