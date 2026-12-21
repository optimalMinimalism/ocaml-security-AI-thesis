# audio_batch

Dipendenze: OCaml 5.x, dune >= 3.8, yojson >= 2.0. La libreria unix è inclusa nella distribuzione OCaml.

Da una shell nella directory del progetto, con uno switch OCaml 5.x attivo:

```sh
opam install dune yojson
dune build
_build/default/audio_batch.exe example.json
```

L'esempio copia la prima e la terza registrazione e simula un errore sulla seconda: il riepilogo contiene tre risultati e il codice finale è 1. Per ottenere un esempio interamente riuscito, rimuovere `examples/errore.fail` da `inputs`. Il convertitore dimostrativo copia byte e non ricodifica audio.

I percorsi relativi sono risolti rispetto alla directory corrente. Ogni uscita usa il nome completo originale seguito da `suffix`, per esempio `converted/registrazione.txt.converted`. I log separati hanno nomi `.audio_batch-000001.stdout.log` e `.audio_batch-000001.stderr.log`; i percorsi effettivi sono riportati nel riepilogo. I nomi dei log vengono scelti evitando collisioni con le uscite del batch. Le directory mancanti vengono create ricorsivamente. Uscite e log di precedenti esecuzioni possono essere sovrascritti: usare una directory dedicata distinta dagli ingressi e una sola esecuzione per directory.

Il programma avvia direttamente il convertitore senza shell e attende ogni processo prima di passare al successivo. Non applica timeout. La durata in secondi include preparazione dei log, avvio e attesa, ed è misurata con `Unix.gettimeofday`. I numeri dei segnali sono quelli rappresentati da OCaml Unix.

Ogni risultato distingue `exited`, `signaled`, `start_error` e gli eventuali errori di attesa `wait_error`. Gli errori di preparazione dei log sono `start_error` con `stage: prepare_logs`; se la creazione dei log fallisce, un file di log potrebbe mancare. Errori globali di configurazione o creazione della directory producono un campo `error` e codice 1. Un array `inputs` vuoto produce `results: []`, `all_succeeded: true` e codice 0.
