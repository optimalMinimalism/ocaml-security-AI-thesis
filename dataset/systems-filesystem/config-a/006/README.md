# disk_report

Dipendenze: OCaml 5.x, Dune 3.x, `unix` e `yojson`. Con opam: `opam install dune yojson`.

Compilazione: `dune build disk_report.exe`.

Esempio:

```sh
mkdir -p example/sub example/cache
printf 'abc' > example/a.txt
printf '12345' > example/sub/b.txt
printf 'ignored' > example/cache/c.txt
dune exec ./disk_report.exe -- example 2 cache
```

JSON atteso (formattato):

```json
{
  "directories": [
    {"path": ".", "file_count": 2, "total_bytes": 8},
    {"path": "sub", "file_count": 1, "total_bytes": 5}
  ],
  "largest_files": [
    {"path": "sub/b.txt", "size_bytes": 5},
    {"path": "a.txt", "size_bytes": 3}
  ],
  "errors": []
}
```
