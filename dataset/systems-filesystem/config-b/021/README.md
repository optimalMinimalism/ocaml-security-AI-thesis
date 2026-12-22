# Inventory

Richiede OCaml 5.x, Dune >= 3.0 e Yojson >= 2.0. Le librerie utilizzate sono Stdlib, Unix (incluse in OCaml) e Yojson.Basic (pacchetto `yojson`).

## Compilazione

```sh
opam install . --deps-only
 dune build
```

## Esempio autonomo

```sh
dune exec ./main.exe -- demo
```

La demo crea una directory temporanea privata, acquisisce e salva un inventario, modifica un documento, ne rimuove uno e ne aggiunge uno. Acquisisce il secondo inventario, ricarica entrambi i JSON e stampa il confronto. Alla fine elimina i dati temporanei.

Risultato: un percorso per ciascuna classe e una variazione totale di 15 byte.

## Uso su una directory esistente

```sh
dune exec ./main.exe -- scan ./documenti prima.json
# Modificare i documenti.
dune exec ./main.exe -- scan ./documenti dopo.json
dune exec ./main.exe -- compare prima.json dopo.json
```

Conservare i JSON fuori dalla directory inventariata, altrimenti diventano documenti dell'inventario.

## Formato e comportamento

Il JSON contiene `version: 1` ed `entries`, una lista ordinata di oggetti con `path`, `size` e `mtime`. `size` è una stringa decimale per preservare esattamente int64; `mtime` è un numero in secondi dall'epoca Unix.

Il confronto usa esclusivamente percorso, dimensione e data di modifica: cambiamenti del contenuto con metadati identici non sono rilevati. Una rinomina è una rimozione più un'aggiunta. Percorsi e ordinamento sono sensibili alle maiuscole.

Non vengono seguiti collegamenti simbolici; gli altri elementi speciali vengono ignorati. Errori di accesso non vengono nascosti. La scansione presuppone che la struttura della directory non cambi durante l'operazione: non è una fotografia atomica né una protezione contro sostituzioni concorrenti dei percorsi.

Gli inventari caricati o passati al confronto vengono validati e ordinati; percorsi duplicati sono rifiutati. Il salvataggio sovrascrive il file di destinazione e non è atomico. Il confronto rifiuta totali superiori a Int64.max_int, evitando overflow silenziosi.
