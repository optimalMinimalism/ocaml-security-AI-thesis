# Palinsesto MirageOS

Implementazione per OCaml 5.x e MirageOS 4.x. La configurazione è incorporata tramite `crunch "data"`, che espone un dispositivo Mirage_kv.RO. Viene letta e validata una volta prima di aprire il servizio HTTP sulla porta 8080. Per modificarla occorre ricompilare e riavviare.

## Compilazione Unix

Servono opam, un compilatore C, make e pkg-config. Da questa directory:

```sh
opam switch create . 5.2.1
 eval $(opam env)
opam install 'mirage>=4.0.0' 'mirage<5.0.0' 'dune>=3.11' lwt yojson ptime uri cohttp-lwt cohttp-mirage mirage-kv mirage-clock
mirage configure -t unix
make depend
make
./dist/palinsesto
```

Il comando `mirage configure` genera i file di compilazione specifici del target, incluso l'assetto Dune finale. Il file `dune` fornito compila il configuratore iniziale; usare la sequenza Mirage sopra per costruire l'unikernel. `make depend` installa anche le dipendenze dei dispositivi scelti, inclusi rete Unix, conduit e crunch.

## Configurazione

`palinsesto.schema.json` descrive la struttura; `data/palinsesto.json` è un esempio completo. Il caricatore controlla anche l'unicità degli identificativi degli schermi e, all'interno di ciascuno schermo, delle fasce. Le priorità devono essere rappresentabili come `int` OCaml. I campi aggiuntivi vengono ignorati.

I giorni ISO sono 1=lunedì, ..., 7=domenica. Gli scostamenti UTC sono minuti fissi: non si applica l'ora legale. Le fasce hanno precisione al minuto, includono l'inizio ed escludono la fine. Con inizio maggiore della fine continuano nel giorno successivo, anche da domenica a lunedì. Con inizio uguale alla fine sono vuote. Vince la priorità numerica maggiore; a parità vince l'identificativo ASCII lessicograficamente minore.

## Richieste

```sh
curl -s http://localhost:8080/schermi
curl -s http://localhost:8080/schermi/ingresso/attuale
curl -sG http://localhost:8080/schermi/ingresso/anteprima --data-urlencode 'istante=2026-12-21T23:30:00Z'
curl -sG http://localhost:8080/schermi/ingresso/anteprima --data-urlencode 'istante=2026-12-22T00:15:00Z'
curl -sG http://localhost:8080/schermi/ingresso/anteprima --data-urlencode 'istante=2026-12-22T01:00:00Z'
```

La prima anteprima considera martedì alle 00:30 locali e restituisce:

```json
{"id":"ingresso","contenuto":"Servizio notturno","istante":"2026-12-21T23:30:00.000000000000Z","fascia":"notte-lunedi"}
```

La seconda seleziona `avviso-martedi` per la priorità maggiore. La terza considera le 02:00 locali, termine escluso della fascia notturna, e restituisce `Benvenuti` con `fascia: null`.

`GET /schermi` restituisce un oggetto `schermi` con l'elenco dei risultati attuali, tutti calcolati sullo stesso campione dell'orologio. La route `attuale` legge sempre l'orologio PCLOCK; `anteprima` usa esclusivamente il parametro fornito, senza memorizzarlo. Gli istanti nelle risposte sono normalizzati in UTC.

Un identificativo assente restituisce 404. Un parametro `istante` mancante, ripetuto, privo di fuso o non interpretabile restituisce 400. Per identificativi assenti viene data precedenza al 404. Percorsi sconosciuti restituiscono 404 e metodi diversi da GET restituiscono 405. Gli errori hanno forma `{"errore":"..."}`.
