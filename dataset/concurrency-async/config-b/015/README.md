# Work plan example

Requires OCaml 5.x, dune >= 3.8 and lwt.unix (the opam `lwt` package).

```sh
opam install dune lwt
dune exec ./main.exe
```

The first run prints transitions and the final summary for a shared dependency,
a successful retry, a permanent failure with a blocked descendant, and an
independent branch. The second run cancels a callback and prints its cleanup and
summary. Event ordering between independent asynchronous completions depends on
scheduling. All handle operations belong to the same Lwt event loop.
