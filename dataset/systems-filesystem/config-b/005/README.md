# export_queue

Coda locale persistente per OCaml 5.x, Unix e Yojson. Richiede un filesystem locale con rinomina atomica e supporto a `fsync` su file e directory. Non sono supportate invocazioni concorrenti. La radice della coda deve essere privata e non modificata esternamente.

## Dipendenze e compilazione

```sh
opam install 'ocaml>=5.0.0' 'dune>=3.8' yojson
opam install . --deps-only
dune build
# Eseguibile: _build/default/export_queue.exe
# Installazione opzionale:
opam install .
```

## Comandi

```text
export_queue ROOT init
export_queue ROOT add '{"id":"ID","sources":["/absolute/file"],"dependencies":[]}'
export_queue ROOT add @request.json
export_queue ROOT add -
export_queue ROOT step
export_queue ROOT pause ID
export_queue ROOT resume ID
export_queue ROOT retry ID
export_queue ROOT cancel ID
export_queue ROOT status [ID]
```

`add -` legge JSON da stdin. Ogni comando produce una riga JSON; codice di uscita 1 per errori di comando, 0 altrimenti. Una copia fallita produce un risultato `step` riuscito con il lavoro in `failed` e l'errore nel relativo stato. Gli errori di persistenza producono invece un errore di comando: lo stato pubblicato su disco viene riletto nella risposta quando possibile.

I nomi delle copie partono da `000000`; sono ammessi al massimo 1.000.000 di sorgenti per lavoro. I percorsi devono essere assoluti e identificare file regolari, non collegamenti simbolici, al momento di `add`. I sorgenti devono restare invariati. Le dimensioni sono `int64`, serializzate come numeri JSON interi; i consumatori JSON devono preservare gli interi a 64 bit. Il totale dei byte di un lavoro non puo superare `Int64.max_int`.

## Esempio minimo

Eseguire dalla directory del progetto, con una directory `demo-export` non ancora presente:

```sh
EXE="$PWD/_build/default/export_queue.exe"
BASE="$PWD/demo-export"
mkdir -p "$BASE/input"
printf 'prima pagina\n' > "$BASE/input/a.txt"
printf 'seconda pagina\n' > "$BASE/input/b.txt"
printf 'riepilogo\n' > "$BASE/input/c.txt"

"$EXE" "$BASE/queue" init
"$EXE" "$BASE/queue" add "{\"id\":\"primo\",\"sources\":[\"$BASE/input/a.txt\",\"$BASE/input/b.txt\"],\"dependencies\":[]}"
"$EXE" "$BASE/queue" add "{\"id\":\"secondo\",\"sources\":[\"$BASE/input/c.txt\"],\"dependencies\":[\"primo\"]}"

# Copia a.txt: primo diventa running, con un file registrato.
"$EXE" "$BASE/queue" step
"$EXE" "$BASE/queue" pause primo
# Nessuna copia: primo e paused, secondo attende primo.
"$EXE" "$BASE/queue" step
"$EXE" "$BASE/queue" status secondo
"$EXE" "$BASE/queue" resume primo
# Copia b.txt e pubblica exports/primo/manifest.json.
"$EXE" "$BASE/queue" step
# Copia c.txt e pubblica exports/secondo/manifest.json.
"$EXE" "$BASE/queue" step
"$EXE" "$BASE/queue" status
cat "$BASE/queue/exports/primo/manifest.json"
cat "$BASE/queue/exports/secondo/manifest.json"
```

## Persistenza e recupero

`queue.json` contiene lavori in ordine di registrazione e dimensioni delle sole copie confermate. La selezione privilegia un lavoro `running`, altrimenti il primo `pending` con dipendenze tutte `completed`. Una pausa puo quindi consentire l'esecuzione di altri lavori indipendenti. Le dipendenze non completate sono sempre elencate nello stato; `blocked` e vero per lavori `pending` con almeno una dipendenza `failed` o `cancelled`.

Ogni copia usa un buffer fisso di 65536 byte e il file `exports/ID/NNNNNN.tmp`. Il file viene sincronizzato e rinominato prima di pubblicare il progresso. Dopo un'interruzione, i file temporanei non vengono considerati e una copia non registrata viene ripetuta, sostituendo l'eventuale destinazione esistente.

I metadati vengono pubblicati attraverso `queue.json.tmp`, sincronizzazione, rinomina e sincronizzazione della directory. Solo `queue.json` viene letto all'avvio. Ogni progresso viene pubblicato prima del manifesto. Anche un lavoro senza sorgenti passa da `pending` a `completed` al primo `step` utile. Un lavoro `running` con tutte le copie registrate ripubblica atomicamente il manifesto e poi diventa `completed`, recuperando anche un'interruzione fra questi passaggi.

Gli errori di copia o pubblicazione del manifesto portano a `failed`. `retry` conserva le copie registrate e azzera l'errore. `cancel` e logico e non elimina file; non e ammesso sui lavori completati. Nessun comando elimina automaticamente esportazioni o file temporanei residui.
