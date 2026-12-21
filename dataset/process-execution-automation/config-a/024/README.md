# Revision boundary

Requires OCaml 5.x, Dune 3.x, and the OCaml Unix library. From the project root:

```sh
chmod +x example/verify.sh
dune exec ./demo.exe -- "$(pwd)/example/verify.sh"
```

The expected boundary is `rev2 -> rev3`. The log is ordered by execution: the endpoints are checked first, followed by the binary-search probes. The search assumes outcomes are monotone; it does not verify unvisited revisions. Revision identifiers must be unique. The verifier must eventually terminate and close its standard output and error streams, including in any child processes it starts.
