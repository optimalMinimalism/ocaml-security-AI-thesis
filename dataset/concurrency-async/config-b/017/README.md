# Batch writer

Dependencies: OCaml 5.x, Dune 3.8 or later, Lwt and lwt.unix (opam package `lwt`).

Run the example with `dune exec ./example.exe`.

All operations must run on the same Lwt event loop. Calls accept measurements synchronously, before returning their promises. Write failures, including callback exceptions, are reported through each affected append promise; flush and close only wait for completion. Cancellation of a caller's returned promise does not cancel the underlying work. The callback must not wait for a flush, close, or append result that depends on its own completion.
