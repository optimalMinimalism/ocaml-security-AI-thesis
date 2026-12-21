# UDP laboratory aggregator

Dependencies: OCaml 5.x, MirageOS and its Unix backend, Dune, Lwt, mirage-stack, mirage-time, mirage-clock, cstruct, ipaddr and yojson. Install the Mirage CLI and configure a Unix build, for example:

```sh
opam switch create . 5.2.1
opam install mirage
mirage configure -t unix
make depend
make
```

`mirage configure` generates the backend-specific `dune` files, launcher and related build files; these generated files are intentionally not checked in. Run the generated executable with four application arguments: listen port, window duration in milliseconds, collector IPv4 address and collector port. For example (the executable name is shown by the build):

```sh
sudo ./dist/lab_aggregator -- 9000 1000 192.0.2.10 9001
```

Configure the Mirage Unix network backend and its interface as appropriate for the host. The application arguments follow the launcher's `--` separator. The Unix backend may require privileges or a configured TAP interface.

Each datagram must be exactly `name=value`, without a newline. Names contain only ASCII letters, digits, `-` and `_`. Values use decimal notation, optionally with a sign, decimal point and decimal exponent; non-finite results are rejected. UDP delivery is best effort. Send failures do not stop aggregation and are not retried. Aggregates use floating-point arithmetic; their internal sum can overflow, while the mean is maintained separately to avoid sum overflow. The implementation uses machine integers for counts and stops updating a metric if its count reaches `max_int`.

## Example

With a 1000 ms window, suppose these payloads arrive at elapsed times 100 ms and 200 ms, respectively:

```text
temperature=21.5
humidity=40
```

No measurements arrive during window 1 (1000–2000 ms). If `temperature=22` arrives at 2100 ms, the collector receives the following JSON datagrams, in unspecified order within a window:

```json
{"window":0,"name":"temperature","count":1,"mean":21.5,"min":21.5,"max":21.5}
{"window":0,"name":"humidity","count":1,"mean":40.0,"min":40.0,"max":40.0}
{"window":2,"name":"temperature","count":1,"mean":22.0,"min":22.0,"max":22.0}
```

There is no datagram for empty window 1. Numeric formatting may vary without changing the JSON values. Window boundaries are measured using the monotonic clock from application startup; an observation exactly on a boundary belongs to the new window.
