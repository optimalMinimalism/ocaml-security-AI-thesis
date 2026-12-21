# scaffold

Eseguibile OCaml 5.x con Unix e Yojson. Dune 3.8 o successivo; nessun'altra libreria esterna.

## Compilazione

Da questa directory, con opam installato e uno switch OCaml 5.x attivo:

```sh
opam install dune yojson
opam exec -- dune build
```

Il binario è `_build/default/src/main.exe`. In alternativa usare `opam exec -- dune exec scaffold -- ...`.

## Esempio minimo

```sh
opam exec -- dune exec scaffold -- example/template/manifest.json output skip example/variables.json
```

Con `output` inizialmente assente, la struttura risultante è:

```text
output/
└── demo/
    ├── empty/
    ├── README.md
    └── assets/
        └── asset.bin
```

`README.md` contiene:

```markdown
# demo
Autore: Ada
```

`asset.bin` contiene esattamente i quattro byte `41 42 43 0a` del file sorgente. Il suffisso non determina il trattamento: `kind: binary` disabilita ogni sostituzione.

Il documento JSON scritto su stdout è:

```json
{"created":["demo/README.md","demo/assets/asset.bin"],"overwritten":[],"skipped":[],"directories_created":["demo","demo/empty","demo/assets"]}
```

Ripetendo il comando con `skip`, i due file compaiono in `skipped` e gli altri array sono vuoti. Usando `overwrite`, compaiono in `overwritten`.

## Comportamento

La sintassi è `scaffold MANIFESTO DESTINAZIONE skip|overwrite VARIABILI.json`. Le variabili sono un oggetto JSON con valori stringa. Il successo termina con codice 0; gli errori con codice 1 e un documento JSON su stdout.

La lettura del modello carica tutti i file testuali prima dell'espansione. I nomi mancanti vengono raccolti da directory, target e testi, ordinati lessicograficamente senza duplicati e restituiti in `error.missing_variables`, prima di qualsiasi creazione. `source` resta letterale ed è relativo alla directory del manifesto. Le sostituzioni non vengono elaborate nuovamente; le sequenze che non rispettano la grammatica `{{[A-Za-z0-9_]+}}` restano letterali.

I target espansi devono essere relativi e non possono contenere componenti `..` o NUL. I componenti vuoti e `.` vengono normalizzati. Il manifesto deve rispettare l'assenza di destinazioni duplicate e conflitti tra file e directory richiesta dal contratto.

Le directory dichiarate vengono elaborate prima dei file. Il report include le directory interne create automaticamente per i genitori, in ordine di creazione; esclude la radice di destinazione e i suoi genitori esterni. I file sono elaborati nell'ordine del manifesto. I target esistenti devono essere file regolari: directory, collegamenti simbolici e altri tipi producono un errore. Anche i componenti interni delle directory devono essere directory reali.

Gli errori riportano `error.operation`, `error.path` quando disponibile e `error.message`, insieme a `summary` con le operazioni completate. Non viene effettuato rollback. Una scrittura fallita può lasciare il file corrente parziale o troncato: quel file non viene aggiunto agli array delle scritture completate. I file binari sono letti solo quando devono essere copiati; con `skip` il loro sorgente non viene aperto.

L'implementazione presuppone che il filesystem non venga modificato concorrentemente durante l'esecuzione; i controlli dei percorsi non costituiscono isolamento contro modifiche concorrenti ostili.
