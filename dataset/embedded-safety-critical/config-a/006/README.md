# Contact panel

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; no additional OCaml libraries are needed.

Run `dune exec ./demo.exe` from this directory. The first pulse is cancelled at 5 ms; the second is confirmed at its theoretical deadline of 30 ms when time advances to 35 ms.

Expected output:

```text
30 ms: start = true
start confirmed: true
```
