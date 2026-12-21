# Description cache example

Requires OCaml 5.x, dune 3.x, and Lwt with its Unix library. For example:

```sh
opam install dune lwt
dune exec ./main.exe
```

The example shares a load between simultaneous requests, advances a supplied clock to the expiry boundary, and retries a failed load.
