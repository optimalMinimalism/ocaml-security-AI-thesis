# Annunciator

Requisiti: OCaml 5.x e Dune >= 3.0. Nessuna libreria esterna: il modulo usa esclusivamente la libreria standard OCaml.

Compilazione ed esempio:

```sh
dune build
dune exec ./example.exe
```

L'API è immutabile: `create` costruisce lo stato; `handle stato evento` restituisce `(nuovo_stato, snapshot)`; `snapshot stato` consulta lo stato senza eventi. Conservare il nuovo stato per la chiamata successiva.

Ogni fronte assente/presente assegna un numero globale distinto, anche se la precedente attivazione dello stesso identificativo era ancora conservata. In tal caso la nuova attivazione sostituisce la precedente e perde il riconoscimento. La rimozione avviene soltanto quando condizione assente e riconoscimento della corrente attivazione coincidono.

Il contatore parte da `1L` e non effettua wraparound: esauriti gli interi positivi `int64`, un nuovo fronte di salita solleva `Invalid_argument`. Lo stato originale rimane utilizzabile.
