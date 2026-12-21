# Folder sync

Requires OCaml 5.x, Dune 3.x, and Yojson (with its `Yojson.Basic` module). Unix is supplied with OCaml.

Example from the project directory (each invocation reopens the persistent state):

```sh
dune build
mkdir -p /tmp/fs-example/left /tmp/fs-example/right /tmp/fs-example/state
printf 'original\n' > /tmp/fs-example/left/document.txt
dune exec ./main.exe -- /tmp/fs-example/left /tmp/fs-example/right /tmp/fs-example/state plan
dune exec ./main.exe -- /tmp/fs-example/left /tmp/fs-example/right /tmp/fs-example/state apply
printf 'left edit\n' > /tmp/fs-example/left/document.txt
printf 'right edit\n' > /tmp/fs-example/right/document.txt
dune exec ./main.exe -- /tmp/fs-example/left /tmp/fs-example/right /tmp/fs-example/state plan
dune exec ./main.exe -- /tmp/fs-example/left /tmp/fs-example/right /tmp/fs-example/state choose document.txt left
dune exec ./main.exe -- /tmp/fs-example/left /tmp/fs-example/right /tmp/fs-example/state apply
```

Use a fresh example directory for a fresh state. `apply` exits with status 1 when an operation fails or a conflict remains unresolved. Metadata and binary snapshots are kept in the state directory; old snapshots are not automatically removed.
