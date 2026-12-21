# Palinsesto MirageOS

La configurazione si trova in `data/palinsesto.json`. Ogni schermo ha un identificativo unico, uno scostamento UTC fisso in minuti, un testo predefinito e un array di fasce. Il giorno ISO va da 1 (lunedì) a 7 (domenica); le ore sono espresse come `HH:MM`. Gli identificativi delle fasce devono essere unici all'interno dello schermo. Gli scostamenti sono fissi e non applicano automaticamente l'ora legale. Intervalli con estremi uguali sono vuoti.

Con OCaml 5, MirageOS 4 e le dipendenze disponibili nell'ambiente opam:

```sh
opam install mirage dune lwt yojson ptime uri cohttp-mirage mirage-kv mirage-clock
mirage configure -t unix
make depend
make
```

Avviare l'eseguibile generato con le opzioni di rete riportate da `--help`. Il servizio ascolta sulla porta 8080. Esempi, assumendo che l'indirizzo configurato sia raggiungibile come localhost:

```sh
curl http://127.0.0.1:8080/schermi
curl http://127.0.0.1:8080/schermi/atrio/attuale
curl 'http://127.0.0.1:8080/schermi/atrio/anteprima?istante=2026-12-21T22%3A30%3A00Z'
```

L'ultima richiesta considera le 23:30 locali di lunedì e seleziona la fascia `notte`. L'istante restituito è normalizzato in UTC. L'anteprima non modifica lo stato del servizio.
