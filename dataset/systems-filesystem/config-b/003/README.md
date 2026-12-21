# scaffold

Eseguibile OCaml 5.x; dipendenze: `unix` (distribuito con OCaml), `yojson`, Dune >= 3.0. Nessun'altra libreria esterna.

## Compilazione

In un ambiente opam con OCaml 5.x:

```sh
opam install dune yojson
dune build
```

Facoltativamente: `opam install .` per installare `scaffold`.

## Utilizzo

```sh
dune exec scaffold -- MANIFEST DESTINAZIONE skip '{"nome":"valore"}'
```

Il quarto argomento è direttamente un oggetto JSON, non un percorso. Per leggere le variabili da un file, usare la sostituzione della shell come nell'esempio seguente.

```sh
dune exec scaffold -- example/manifest.json output skip "$(cat example/variables.json)"
```

Su una destinazione inizialmente assente si ottiene:

```text
output/
└── demo/
    ├── empty/
    ├── README.md
    └── assets/
        └── raw.dat
```

`README.md` contiene:

```text
# demo
Autore: Ada
```

`raw.dat` rimane identico alla sorgente, compreso il testo letterale `{{non_sostituire}}`. L'esempio binario usa byte stampabili per poter essere distribuito come file di testo; anche byte NUL e sequenze non UTF-8 vengono copiati senza modifiche.

Output JSON:

```json
{"created":["demo/README.md","demo/assets/raw.dat"],"overwritten":[],"skipped":[],"directories_created":["demo","demo/empty","demo/assets"]}
```

Ripetere il comando con `skip` lascia invariati i file e li elenca in `skipped`. Con `overwrite` li riscrive e li elenca in `overwritten`.

## Semantica ed errori

- Tutti i contenuti text vengono letti prima di qualsiasi creazione, anche quando il target verrà saltato. Le sorgenti binary vengono lette solo quando effettivamente copiate.
- `source` è letterale e relativo alla directory del manifesto. Non subisce sostituzioni.
- I segnaposto validi sono `{{nome}}`, con uno o più caratteri ASCII alfanumerici o underscore. Le altre sequenze rimangono letterali. I valori inseriti non vengono nuovamente espansi.
- Se mancano variabili, il processo restituisce codice 1 e un documento JSON con `error.type` uguale a `missing_variables`, `error.names` ordinato senza duplicati e tutti gli array del riepilogo vuoti. Non viene creata nemmeno la radice di destinazione.
- Le destinazioni espanse devono essere relative, non vuote e senza componenti `..` o byte NUL. I componenti `.` e quelli vuoti vengono normalizzati. Il manifesto deve rispettare l'assenza di duplicati e conflitti richiesta dal contratto.
- Le directory dichiarate vengono elaborate prima dei file. Le directory genitrici vengono registrate nell'ordine della loro creazione. La radice di destinazione e i suoi eventuali genitori esterni non compaiono in `directories_created`.
- `skip` si applica ai soli file regolari esistenti. Directory, link simbolici e altre voci speciali al posto di un file producono errore. Anche i componenti directory incontrati sotto la destinazione devono essere directory reali, non link simbolici.
- Gli errori restituiscono codice 1 e un unico documento JSON su stdout: `error` indica operazione, percorso e messaggio; gli array riportano il lavoro completato prima dell'errore. Il successo restituisce codice 0.
- Non viene eseguito rollback: una scrittura fallita può lasciare un file parziale, non registrato come completato. La destinazione non deve essere modificata contemporaneamente da altri processi; i controlli sui percorsi non costituiscono un isolamento contro modifiche concorrenti ostili.
- I contenuti vengono mantenuti in memoria. I file sono copiati come byte, senza conservare permessi o metadati delle sorgenti. I nuovi permessi richiesti sono 0755 per directory e 0644 per file, soggetti alla umask.

Esempio di errore per variabili mancanti:

```sh
dune exec scaffold -- example/manifest.json unused-output skip '{}'
```

```json
{"error":{"type":"missing_variables","names":["author","project"]},"created":[],"overwritten":[],"skipped":[],"directories_created":[]}
```
