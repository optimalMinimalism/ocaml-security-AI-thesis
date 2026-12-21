# file_parts

Dipendenze: OCaml 5.x, dune 3.8 o successivo, yojson e unix. Con opam:

```sh
opam install dune yojson
dune build
```

Esempio:

```sh
printf 'abcdef' > esempio.txt
dune exec ./file_parts.exe -- split esempio.txt volumi 4
cat volumi/index.json
dune exec ./file_parts.exe -- join volumi/index.json ricomposto.txt
cat ricomposto.txt
```

L'indice prodotto è equivalente a:

```json
{"original_name":"esempio.txt","total_bytes":6,"parts":[{"name":"part-000001","size_bytes":4},{"name":"part-000002","size_bytes":2}]}
```

Entrambi i comandi stampano `{"part_count":2,"total_bytes":6}`. Il contenuto ricomposto è `abcdef`. La directory di uscita e il file di destinazione non devono esistere. Gli errori sono oggetti JSON su stderr con `path` ed `error`.
