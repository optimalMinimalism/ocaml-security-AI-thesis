# Line index

Requires OCaml 5.x, Dune 3.x, Unix (distributed with OCaml), and Yojson (providing Yojson.Basic).

Build and run the example:

```sh
printf 'first\nsecond\nthird\nfourth\n' > sample.txt
dune exec ./main.exe -- sample.txt sample.index.json
```

The example builds the index and prints three lines starting at line 2. Existing indexes can be loaded with `Line_index.open_index`.

The index holds one byte offset per line in memory. It detects changes through file size and modification time; changes that preserve both cannot be detected. Avoid modifying the text or index concurrently with index operations, and use distinct paths for the text and index.
