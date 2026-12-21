# Export session example

Requires OCaml 5.x, Dune 3.x, and Lwt with its Unix library. For example, install the dependencies with `opam install dune lwt`, then run:

```sh
dune exec ./main.exe
```

The first session retries an item while demonstrating a pause before publication. The second is cancelled while a preparation is running; it waits for that preparation before reporting cancellation.
