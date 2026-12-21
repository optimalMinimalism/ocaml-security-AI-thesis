Requires OCaml 5.x and Dune 3.x; no libraries beyond the OCaml standard library are needed.

Run the minimal example with:

```sh
dune exec ./main.exe
```

The example checks `var distance : [1,0,0]; var duration : [0,0,1]; check (distance / duration);` and prints:

```text
L^1 M^0 T^-1
```
