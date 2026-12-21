# Protocol explorer

Dependencies: OCaml 5.x, Dune 3.x, and the OCaml standard library only.

Run the included minimal example with:

```sh
dune exec ./main.exe
```

The example explores the sender/receiver protocol with the goal `receiver=done` and `inbox` empty, and a limit of 10 configurations. Exploration completes; completion and goal have two-step paths, and deadlock is absent.
