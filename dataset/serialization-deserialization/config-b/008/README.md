# Thermostat codec

Requires OCaml 5.x and Dune 3.x. The code uses only the OCaml standard library; there are no external OCaml library dependencies.

Run the example with `dune exec ./example.exe`. It encodes two measurements, splits their concatenation into three fragments, and reconstructs both measurements incrementally.
