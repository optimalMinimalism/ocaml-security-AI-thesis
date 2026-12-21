# Irrigazione simulata

Servizio OCaml a secondi discreti. Le quantità sono millilitri e secondi interi. Occorre un host UNIX a 64 bit, OCaml 5.x e Mirage 4.x. Il backend scrivibile è Mirage_kv_unix; la directory `dati` deve esistere ed essere scrivibile. Avviare sempre il programma dalla directory del progetto per riutilizzare lo stesso archivio. Una sola istanza deve usare la directory.

## Compilazione UNIX

```sh
opam switch create . 5.2.1
opam install 'mirage>=4.0.0' 'mirage<5.0.0' dune lwt yojson uri mirage-kv mirage-kv-unix mirage-time cohttp-lwt cohttp-mirage ppx_deriving_yojson
mkdir -p dati
mirage configure -t unix
make depend
make
./dist/irrigazione --help
./dist/irrigazione
```

Mirage genera i file di build dell'eseguibile; il `dune` fornito compila i moduli condivisi. La configurazione è incorporata tramite crunch. Il backend di rete UNIX predefinito può richiedere la configurazione TAP dell'host: usare le opzioni di rete mostrate da `--help`, oppure configurare Mirage con `--net=socket` per usare il backend socket disponibile sulla propria installazione. Il servizio ascolta sulla porta TCP 8080. Negli esempi impostare `BASE` sull'indirizzo raggiungibile dell'unikernel.

## JSON

`configurazione/configurazione.json` è il formato completo della configurazione. Sono ammesse da 1 a 100 zone con nomi univoci; portate, durate e capacità sono comprese tra 1 e 1000000. Una richiesta contiene da 1 a 100 passi. Un rabbocco accetta qualsiasi intero positivo rappresentabile dal runtime; il volume effettivamente aggiunto viene limitato allo spazio disponibile.

Creazione: `{"zone":[{"zona":"prato"},{"zona":"orto","durata":2}]}`. Ogni durata omessa viene sostituita con quella della configurazione. Rabbocco: `{"volume":50}`. Le azioni pausa, riprendi e annulla non richiedono un corpo.

`esempi/stato.json` documenta lo snapshot completo, comprese le rappresentazioni delle varianti generate da ppx_deriving_yojson. Il file effettivo è `dati/stato.json`. La configurazione inclusa deve coincidere con quella incorporata nel programma. Non copiare lo snapshot di esempio sopra un archivio in uso.

`GET /stato` espone tutti i cicli e lo stato del servizio. `GET /cicli/1` espone un ciclo, compresi quelli terminati. Le risposte di modifica includono lo stato aggiornato; un rabbocco include `volume_aggiunto`. I JSON non validi ricevono 400, gli identificativi assenti 404, le transizioni incompatibili 409 e gli errori di persistenza 503.

## Esempio con due cicli

Eseguire su un archivio inizialmente vuoto. Il polling evita di dipendere dalla velocità delle richieste. Richiede curl e jq.

```sh
BASE=http://127.0.0.1:8080
curl -sS -X POST "$BASE/cicli" -H 'Content-Type: application/json' \
  -d '{"zone":[{"zona":"prato"},{"zona":"orto"}]}'
curl -sS -X POST "$BASE/cicli" -H 'Content-Type: application/json' \
  -d '{"zone":[{"zona":"orto","durata":1}]}'

# Dopo due tick il volume è zero; il primo ciclo conserva un secondo di prato.
until curl -fsS "$BASE/cicli/1" | jq -e '.motivo_sospensione == "acqua"' >/dev/null; do sleep 0.1; done
curl -sS "$BASE/stato"

# La pausa manuale sostituisce il motivo acqua e conserva il turno.
curl -sS -X POST "$BASE/cicli/1/pausa"
# Ripristina il volume a 100 ma lascia il ciclo in pausa manuale.
curl -sS -X POST "$BASE/serbatoio/rabbocco" \
  -H 'Content-Type: application/json' -d '{"volume":1000}'
```

Arrestare il processo e riavviare lo stesso eseguibile dalla stessa directory, senza cancellare `dati`. Il primo ciclo resta in pausa, con un secondo residuo nella zona prato; il secondo resta in coda. Il tempo trascorso a processo spento non produce consumo.

```sh
curl -sS "$BASE/stato"
curl -sS -X POST "$BASE/cicli/1/riprendi"
until curl -fsS "$BASE/cicli/2" | jq -e '.stato == "completato"' >/dev/null; do sleep 0.1; done
curl -sS "$BASE/stato"
# Volume finale: 30. Consumi: ciclo 1 = 70, ciclo 2 = 20.
```

## Ordinamento e persistenza

Un unico mutex comprende transizione, scrittura KV e pubblicazione dello stato. I GET vedono soltanto stati pubblicati. La risposta HTTP segue il completamento di `Store.set`. Ogni tick completato salva prima di programmare il successivo: il tempo di scrittura non genera tick arretrati. Pausa e cambio di zona invalidano il timer precedente; rabbocchi e accodamenti che lasciano invariata la zona attiva conservano il timer già programmato.

Un errore di scrittura congela il servizio sul precedente stato pubblicato. GET /stato mostra `errore_persistenza`; le successive modifiche ricevono 503. Lo snapshot corrotto o incompatibile al riavvio congela il servizio senza sovrascriverlo. Gli errori della configurazione impediscono l'avvio.

La durabilità e l'atomicità di una singola scrittura dipendono dal backend Mirage_kv.RW. Il contratto Mirage KV non garantisce fsync o transazioni resistenti alla perdita improvvisa di alimentazione: questo esempio conserva i dati fra arresti e riavvii ordinari, ma non promette recupero dell'ultima scrittura dopo un guasto del filesystem o una scrittura interrotta. Una richiesta la cui connessione si interrompe durante il salvataggio può comunque risultare applicata; l'API non implementa chiavi di idempotenza.
