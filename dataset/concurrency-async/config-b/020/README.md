# Quiz tournament

Dependencies: OCaml 5.x, Dune 3.x, Lwt with `lwt.unix` (opam packages: `ocaml`, `dune`, `lwt`).

Build and run:

```sh
dune build
dune exec ./example.exe
```

The example has two players answer the ordinary question correctly, then only Alice answers the tiebreak. Its timer expires and Alice wins. Scores remain tied at one point because the tiebreak does not change ordinary scores.

The API is synchronous for commands and snapshots, and asynchronous for completion. Call it from a single Lwt event-loop domain. The public deadline is an absolute Unix timestamp for display; expiry is driven by `Lwt_unix.sleep`, and commands and timer callbacks take effect in event-loop processing order. Player identifiers remain reserved after withdrawal. In the lobby, withdrawal does not finish the tournament; at least two active players are needed to start. Question identifiers must be unique, including the tiebreak question.
