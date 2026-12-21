# file_parts

Dipendenze: OCaml 5.x, dune 3.8 o successiva, yojson e la libreria unix distribuita con OCaml.

```sh
opam install dune yojson
dune build ./file_parts.exe
```

Esempio (le destinazioni `volumi` e `ricomposto.txt` non devono esistere):

```sh
printf 'Hello world!' > esempio.txt
dune exec ./file_parts.exe -- split esempio.txt volumi 5
# {"part_count":3,"total_bytes":12}
cat volumi/index.json
dune exec ./file_parts.exe -- join volumi/index.json ricomposto.txt
# {"part_count":3,"total_bytes":12}
cat ricomposto.txt
# Hello world!
```

L'indice prodotto è equivalente a:

```json
{
  "original_name": "esempio.txt",
  "total_bytes": 12,
  "parts": [
    {"name": "part-000001", "size_bytes": 5},
    {"name": "part-000002", "size_bytes": 5},
    {"name": "part-000003", "size_bytes": 2}
  ]
}
```

Gli errori operativi sono oggetti JSON su stderr con `error` e `path`. Le destinazioni vengono create in modo esclusivo; eventuali file già scritti non vengono eliminati in caso di errore. I nomi delle parti nell'indice devono essere nomi semplici nella directory dell'indice, senza separatori di percorso. I file sorgenti non devono essere modificati contemporaneamente all'esecuzione.
