# Text archive

Requires OCaml 5.x, dune 3.x, Unix and Yojson (for example `opam install dune yojson`). Build with `dune build`. Output and errors are JSON. The archive directory must be outside the document directory. Only one invocation may operate on an archive at a time; documents must remain unchanged during an update. Completed steps persist via an atomic rename of the JSON archive file.

Example, from the project directory:

```sh
mkdir -p /tmp/notes-example /tmp/index-example
printf 'Hello world\n' > /tmp/notes-example/a.txt
printf 'Hello again\n' > /tmp/notes-example/b.txt
dune exec ./main.exe -- init /tmp/notes-example /tmp/index-example
dune exec ./main.exe -- begin-update /tmp/index-example
dune exec ./main.exe -- step /tmp/index-example 1
dune exec ./main.exe -- step /tmp/index-example 1
dune exec ./main.exe -- publish /tmp/index-example
dune exec ./main.exe -- search /tmp/index-example all hello world
printf 'Hello changed world\n' > /tmp/notes-example/a.txt
printf 'Another changed document\n' > /tmp/notes-example/b.txt
dune exec ./main.exe -- begin-update /tmp/index-example
dune exec ./main.exe -- step /tmp/index-example 1
dune exec ./main.exe -- status /tmp/index-example
dune exec ./main.exe -- step /tmp/index-example 1
dune exec ./main.exe -- publish /tmp/index-example
dune exec ./main.exe -- search /tmp/index-example any changed
```

If a file fails, correct the underlying problem, then run `retry ARCHIVE` followed by further `step` commands. `cancel ARCHIVE` discards the pending update. Search splits arguments into ASCII alphanumeric words and returns zero counts for requested words absent from matching lines.
