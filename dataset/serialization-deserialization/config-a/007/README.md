Requires OCaml 5.x, Dune 3.x and the OCaml `csv` library. For example, install them with `opam install dune csv`, then run `dune exec ./example.exe`.

The example imports two trips, including an empty arrival and a time after midnight, and prints their canonical CSV representation. Empty trips have no CSV records and therefore cannot be represented in this format.
