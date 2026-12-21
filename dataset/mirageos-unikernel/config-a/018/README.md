# Trail router

The unikernel loads `data/trails.json` from its read-only Mirage KV store at startup. Edges are bidirectional. The `edges` field of a successful response contains edge identifiers in traversal order. Path selection minimizes the requested metric, then the number of edges, then the lexicographic sequence of edge identifiers. Totals must fit in an OCaml integer; otherwise the service returns HTTP 500 with reason `total_overflow`.

## Build and run

Use OCaml 5.x and install MirageOS and the package dependencies in an opam switch:

```sh
opam install mirage lwt yojson uri cohttp cohttp-mirage mirage-stack mirage-kv
mirage configure -t unix
make depend
make
sudo ./dist/trail_router.hvt
```

The exact executable and network setup depend on the selected Mirage target and local Mirage version. For a Unix target, run the generated Unix executable and configure its network interface according to the generated `--help` output. The service listens on TCP port 8080.

Example requests, replacing `HOST` with the unikernel's reachable address:

```sh
curl 'http://HOST:8080/route?from=A&to=C&metric=minutes'
curl 'http://HOST:8080/route?from=A&to=C&metric=meters&closed=e2'
```
