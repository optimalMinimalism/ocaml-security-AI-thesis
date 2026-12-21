# export_queue

Richiede OCaml 5.x, dune >= 3.10 e yojson. `unix` è distribuito con OCaml.

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.10' yojson
dune build
```

Eseguibile: `_build/default/export_queue.exe`. Non servono servizi residenti.

Sintassi:

```text
export_queue ROOT init
export_queue ROOT add '{"id":"ID","sources":["/percorso/assoluto"],"dependencies":[]}'
export_queue ROOT step
export_queue ROOT pause ID
export_queue ROOT resume ID
export_queue ROOT retry ID
export_queue ROOT cancel ID
export_queue ROOT status [ID]
```

`ROOT` deve avere una directory genitore esistente. Ogni comando produce una riga JSON: `ok`, `jobs`, e, per i comandi riusciti, `affected_id` (null quando non viene selezionato alcun lavoro). Gli errori includono `error` e, quando leggibile, lo stato pubblicato. Il codice di uscita è 1 per errori, inclusa una copia fallita; è 0 per un passo senza lavori eseguibili. Con `status ID`, `jobs` contiene soltanto quel lavoro. I byte sono numeri JSON interi a 64 bit: i consumatori devono evitare conversioni in floating point.

I nomi delle copie iniziano da `000001`. Il progresso è un prefisso ordinato dei sorgenti; i temporanei e le copie non ancora registrate non contribuiscono ai byte. Il manifesto usa nomi relativi alla directory del lavoro. `blocked` indica un pending con almeno una dipendenza diretta failed o cancelled; `unfinished_dependencies` elenca tutte le dipendenze dirette non completed, anche pending, running e paused.

Esempio completo, dalla directory del progetto:

```sh
mkdir -p /tmp/export-demo-input
printf 'Primo documento\n' > /tmp/export-demo-input/a.txt
printf 'Secondo documento\n' > /tmp/export-demo-input/b.txt

_build/default/export_queue.exe /tmp/export-demo-queue init
_build/default/export_queue.exe /tmp/export-demo-queue add '{"id":"prima","sources":["/tmp/export-demo-input/a.txt","/tmp/export-demo-input/b.txt"],"dependencies":[]}'
_build/default/export_queue.exe /tmp/export-demo-queue add '{"id":"seconda","sources":["/tmp/export-demo-input/a.txt"],"dependencies":["prima"]}'

# Copia 000001 di prima; prima resta running.
_build/default/export_queue.exe /tmp/export-demo-queue step
_build/default/export_queue.exe /tmp/export-demo-queue pause prima

# Nessuna copia: prima è paused e seconda attende prima.
_build/default/export_queue.exe /tmp/export-demo-queue step
_build/default/export_queue.exe /tmp/export-demo-queue status
_build/default/export_queue.exe /tmp/export-demo-queue resume prima

# Copia 000002 e pubblica exports/prima/manifest.json.
_build/default/export_queue.exe /tmp/export-demo-queue step

# Copia 000001 e pubblica exports/seconda/manifest.json.
_build/default/export_queue.exe /tmp/export-demo-queue step
_build/default/export_queue.exe /tmp/export-demo-queue status seconda
cat /tmp/export-demo-queue/exports/prima/manifest.json
cat /tmp/export-demo-queue/exports/seconda/manifest.json
```

Usare percorsi nuovi per ripetere l'esempio. `init` rifiuta una coda con `queue.json` già presente. La directory della coda deve essere privata e gestita esclusivamente da questo programma; non sono supportate invocazioni concorrenti o modifiche esterne ai metadati. I sorgenti devono restare invariati. Sono ammessi al massimo 999999 sorgenti per lavoro.

`queue.json` è l'unico stato autorevole. Le scritture usano temporanei, fsync e rename sullo stesso filesystem; i temporanei residui vengono ignorati e sovrascritti. Dopo un'interruzione si continua il running: una copia non registrata viene ripetuta, mentre un manifesto non pubblicato viene ricreato senza ricopiare elementi registrati. I commit del progresso precedono la pubblicazione del manifesto, che precede il commit completed. Le transizioni non valide non scrivono metadati. Gli errori di persistenza vengono restituiti direttamente: il comando successivo rilegge sempre il file pubblicato.

La durabilità richiede un filesystem locale con rename atomico e supporto a fsync sui file e sulle directory. Il totale dei byte registrati per lavoro deve rientrare in un intero signed a 64 bit. `cancel` conserva i file; `retry` conserva il progresso e azzera l'ultimo errore. Un lavoro senza sorgenti viene completato da uno step utile.
