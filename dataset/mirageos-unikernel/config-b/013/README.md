# Palinsesto MirageOS

Il file `data/palinsesto.json` è sia un esempio minimo sia lo schema concreto della configurazione. Il campo `giorno` è ISO 8601: lunedì = 1, domenica = 7. Le ore sono stringhe `HH:MM` a precisione di minuto; lo scostamento fisso è in minuti, compreso tra -1439 e 1439. Gli identificativi devono essere non vuoti e univoci rispettivamente tra schermi e tra fasce dello stesso schermo. L'intervallo è [inizio, fine); ore uguali indicano una fascia vuota. La configurazione è letta una sola volta all'avvio.

## Compilazione Unix

Con OCaml 5.x e opam installati:

```sh
opam install mirage yojson ptime uri cohttp-mirage lwt mirage-kv mirage-clock
mirage configure -t unix
make depend
make
./dist/palinsesto --help
./dist/palinsesto
```

Mirage genera i file di build necessari durante la configurazione; le opzioni effettive di rete e porta sono riportate da `--help`. L'esempio seguente assume che il server sia raggiungibile su `localhost:8080`; configurare la porta di conseguenza.

```sh
curl http://localhost:8080/schermi
curl http://localhost:8080/schermi/atrio/attuale
curl -G http://localhost:8080/schermi/atrio/anteprima \
  --data-urlencode 'istante=2026-12-21T22:30:00Z'
curl -G http://localhost:8080/schermi/atrio/anteprima \
  --data-urlencode 'istante=2026-12-22T01:00:00Z'
```

Il primo istante di anteprima è lunedì alle 23:30 locali e seleziona `notte-lunedi`; il secondo è martedì alle 02:00 locali, cioè all'estremo escluso, e seleziona il contenuto predefinito. L'istante restituito è normalizzato a UTC. Le anteprime non modificano lo stato del servizio. Codificare gli identificativi come singoli segmenti URL e i valori della query con percent-encoding.
