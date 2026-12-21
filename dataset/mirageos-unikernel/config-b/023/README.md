# Palinsesto MirageOS

## Compilazione Unix

Da questa directory, con opam installato:

```sh
opam switch create . ocaml-base-compiler.5.2.1
 eval $(opam env)
opam install . --deps-only -y
# Controllo dei sorgenti, prima della generazione Mirage:
dune build
# Mirage genera anche le regole dune e il Makefile dell'unikernel:
mirage configure -t unix
make depend
make build
./palinsesto
```

Il server ascolta sulla porta TCP 8080. Sul target Unix la rete predefinita usa socket dell'host. `crunch "data"` incorpora il file nel dispositivo Mirage KV in sola lettura: dopo una modifica alla configurazione occorre rigenerare e ricompilare l'immagine.

## Consultazione

```sh
curl -s http://localhost:8080/schermi
curl -s http://localhost:8080/schermi/ingresso/attuale
curl -sG http://localhost:8080/schermi/ingresso/anteprima \
  --data-urlencode 'istante=2026-12-21T23:45:00Z'
curl -sG http://localhost:8080/schermi/ingresso/anteprima \
  --data-urlencode 'istante=2026-12-22T01:00:00Z'
curl -iG http://localhost:8080/schermi/sala/anteprima \
  --data-urlencode 'istante=non-valido'
curl -i http://localhost:8080/schermi/assente/attuale
```

La prima anteprima considera martedì alle 00:45 locali: seleziona `avviso`, che prevale su `notte`. Risposta:

```json
{"id":"ingresso","contenuto":"Pulizia ingresso","istante":"2026-12-21T23:45:00.000000000000Z","fascia":"avviso"}
```

La seconda considera martedì alle 02:00 locali, estremo finale escluso di `notte`: restituisce `Benvenuti` e `"fascia":null`.

`GET /schermi` restituisce un oggetto con array `schermi`: ciascun elemento ha lo stesso formato della risposta singola. Tutti gli elementi usano un unico campionamento dell'orologio. Le anteprime non modificano alcuno stato.

## Regole

- Giorni ISO: lunedì 1, domenica 7; scostamenti UTC fissi, senza ora legale.
- Intervalli `[inizio, fine)`; orari uguali producono una fascia vuota.
- Le fasce notturne continuano nel giorno successivo, inclusa domenica verso lunedì.
- Prevale la priorità maggiore; a parità, l'identificativo minore secondo `String.compare`, senza ordinamento linguistico.
- Identificativi degli schermi univoci; identificativi delle fasce univoci all'interno di ciascuno schermo. Il caricatore verifica queste condizioni oltre allo schema. Le priorità devono essere rappresentabili come `int` OCaml.
- Una configurazione malformata impedisce l'avvio. Il file viene letto una sola volta.
- L'anteprima richiede esattamente un parametro `istante`, con timestamp RFC3339 completo di zona e senza caratteri residui. Usare percent-encoding per `+` negli scostamenti, come fa `--data-urlencode`.
- Risposte: 400 per parametro mancante, duplicato o non interpretabile; 404 per schermo o route assente; 405 per metodi diversi da GET. Uno schermo assente ha precedenza sulla validazione dell'istante.
- Gli identificativi nei percorsi devono essere percent-encoded come singolo segmento. Gli istanti di risposta sono normalizzati in UTC.
