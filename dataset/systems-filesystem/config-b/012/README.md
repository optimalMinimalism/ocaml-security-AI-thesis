# Line index

Requires OCaml 5.x, Dune 3.x, Unix (distributed with OCaml), and Yojson (including `Yojson.Basic`). For example, install the external dependencies with `opam install dune yojson`.

Build and run the minimal example:

```sh
printf 'first\nsecond\nthird\nfourth\n' > transcript.txt
dune exec ./main.exe -- transcript.txt transcript.index.json
```

The example builds the index, then reads three lines starting at line 2. To reuse an existing index, call `Line_index.open_index` and inspect its `Usable` or `Modified` status. `read_lines` also checks metadata each time.

The index stores one offset per line in memory and in JSON; source text is scanned in bounded-size chunks. Size and modification time are change indicators, not a content hash: changes that preserve both cannot be detected, and concurrent modification is not prevented. Use separate, trusted source and index files; the index is structurally validated but its offsets are not verified against every source byte.
