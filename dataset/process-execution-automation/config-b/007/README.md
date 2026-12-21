# audio_batch

Dipendenze: OCaml 5.x, dune >= 3.8, yojson >= 2.0. `unix` è distribuita con OCaml.

## Esempio minimo

Dalla directory del progetto, con uno switch opam OCaml 5.x attivo:

```sh
opam install dune yojson
opam exec -- dune build
opam exec -- dune exec ./audio_batch.exe -- example/config.json
```

Il convertitore dimostrativo copia i dati senza transcodificarli. L'esempio produce `example/output/registrazione.txt.converted` e due log separati. Per audio reale sostituire `converter`, `common_args`, `inputs` e `suffix` nella configurazione.

Per avere un comando chiamato esattamente `audio_batch`:

```sh
mkdir -p bin
cp _build/default/audio_batch.exe bin/audio_batch
./bin/audio_batch example/config.json
```

## Comportamento

I percorsi relativi sono risolti rispetto alla directory corrente, non rispetto al file JSON. Il programma avvia direttamente il convertitore senza shell; gli argomenti sono trasmessi senza interpretazione. Lo stdin del convertitore è ereditato.

La directory di destinazione viene creata ricorsivamente. Il nome di uscita è il nome di base completo dell'ingresso seguito da `suffix`, che non può contenere `/`. I nomi dei log sono assegnati evitando collisioni con i nomi delle uscite della stessa esecuzione. File di uscita e log preesistenti possono essere sovrascritti: utilizzare una directory dedicata e configurazioni attendibili, senza indicare come uscite file sorgente da conservare. Non eseguire contemporaneamente più batch nella stessa directory.

Ogni risultato contiene percorsi, durata in secondi, `success` e `status`. Gli stati principali sono `exited` con `code`, `signaled` con `signal` OCaml e `startup_error` con `message`. Un errore di apertura dei log è un errore di avvio; un eventuale errore di attesa è `wait_error`. I file parziali prodotti da conversioni fallite non vengono cancellati. La durata usa l'orologio di sistema ed è limitata inferiormente a zero.

Il riepilogo JSON è l'unico output su stdout del batch. Gli errori globali di configurazione o preparazione sono riportati nel campo `error`. Il codice finale è 0 soltanto se tutto riesce, inclusa una lista di ingressi vuota, altrimenti è 1. Le conversioni sono sequenziali e continuano dopo gli errori individuali.
