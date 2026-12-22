# Inventory

Richiede OCaml 5.x, Dune >= 3.0 e Yojson. Le librerie utilizzate sono Stdlib, Unix e Yojson.Basic; Stdlib e Unix sono distribuite con OCaml.

Installazione delle dipendenze in uno switch OCaml 5.x:

```sh
opam install 'dune>=3.0' yojson
```

Compilazione ed esecuzione:

```sh
opam exec -- dune build
opam exec -- dune exec ./main.exe
```

L'esempio crea una directory temporanea, acquisisce e salva un inventario, modifica un file, ne rimuove uno e ne aggiunge uno. Acquisisce il secondo inventario, ricarica entrambi i JSON e stampa il confronto. I file temporanei vengono eliminati al termine.

Risultato atteso: un file per ciascuna classe, dimensione iniziale 12 byte, finale 13 byte, variazione +1 byte.

Uso su una directory esistente:

```ocaml
let before = Inventory.scan "/percorso/documenti" in
Inventory.save "prima.json" before;
(* Dopo le modifiche alla directory: *)
let after = Inventory.scan "/percorso/documenti" in
Inventory.save "dopo.json" after;
let result = Inventory.compare (Inventory.load "prima.json") after in
Printf.printf "Variazione: %+Ld byte\n" result.size_delta
```

Salvare i JSON fuori dalla directory inventariata evita di includerli nelle rilevazioni successive. I percorsi sono relativi alla radice; gli inventari non memorizzano il percorso assoluto della radice. Le dimensioni JSON sono stringhe decimali per preservare la precisione int64. Le date sono numeri float in secondi dall'epoca Unix.

Il confronto usa esclusivamente dimensione e mtime: variazioni del contenuto che preservano entrambi non sono rilevate. La scansione richiede una directory stabile durante l'operazione; modifiche concorrenti possono produrre errori o una rilevazione non coerente. I collegamenti simbolici osservati tramite lstat vengono ignorati; la scansione non costituisce una protezione contro sostituzioni concorrenti dei percorsi.
