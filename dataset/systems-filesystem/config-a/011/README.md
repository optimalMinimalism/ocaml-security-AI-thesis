# Inventory

Requires OCaml 5.x, Dune 3.x, Unix and Yojson (for example: `opam install dune yojson`).

Example, with snapshot files outside the inventoried directory:

```sh
mkdir documents
printf 'first\n' > documents/example.txt
dune exec ./main.exe -- scan documents before.json
printf 'second\n' >> documents/example.txt
dune exec ./main.exe -- scan documents after.json
dune exec ./main.exe -- compare before.json after.json
```

JSON stores sizes as decimal strings to preserve 64-bit precision. Filesystem errors propagate to the caller. Inventories are observations of a changing filesystem, not atomic snapshots. Total sizes and their difference use signed 64-bit arithmetic.
