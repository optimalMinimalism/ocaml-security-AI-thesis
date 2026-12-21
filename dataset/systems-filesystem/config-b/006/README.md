# disk_report

Dipendenze: OCaml 5.x, Dune 3.x, `unix` e `yojson`. Con opam: `opam install dune yojson`.

Compilazione: `dune build disk_report.exe`.

Esempio (in una shell POSIX):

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

I nomi esclusi sono confrontati esattamente con il nome di ogni directory discendente. I file sono verificati aprendo il percorso in lettura; i loro contenuti non sono letti. Il filesystem può cambiare durante la scansione: il rapporto non costituisce un'istantanea atomica.
