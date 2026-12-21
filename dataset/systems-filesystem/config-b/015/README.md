# Folder sync

Dependencies: OCaml 5.x, dune 3.8 or later, and Yojson (with `Yojson.Basic`); Unix is included with OCaml. Install, for example, with `opam install dune yojson`, then run `dune build`.

Example (each invocation reopens the persisted state):

```sh
mkdir -p /tmp/folder-sync-example/left /tmp/folder-sync-example/right /tmp/folder-sync-example/state
printf 'original\n' > /tmp/folder-sync-example/left/doc.txt
L=/tmp/folder-sync-example/left
R=/tmp/folder-sync-example/right
S=/tmp/folder-sync-example/state
dune exec ./main.exe -- "$L" "$R" "$S" plan
dune exec ./main.exe -- "$L" "$R" "$S" apply
printf 'left edit\n' > "$L/doc.txt"
printf 'right edit\n' > "$R/doc.txt"
dune exec ./main.exe -- "$L" "$R" "$S" plan
dune exec ./main.exe -- "$L" "$R" "$S" choose doc.txt left
dune exec ./main.exe -- "$L" "$R" "$S" apply
```

The collections and state directory must be disjoint absolute directories. Output is JSON. Blob files are retained even after they become unreferenced; remove the entire state directory only when its history is no longer needed. Scanning or metadata failures abort the command; individual application failures are reported per path. The implementation assumes a single process, no concurrent external changes, and no structural file/directory conflicts.
