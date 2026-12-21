Requires OCaml 5.x and Dune 3.x. The only library used is the OCaml standard library; no external OCaml libraries are required.

Run the example with `dune exec ./example.exe`. It starts the long transaction, cancels a waiting transaction at time 2, expires the higher-priority urgent transaction at time 3 while the bus is occupied, and completes the long transaction at time 10.
