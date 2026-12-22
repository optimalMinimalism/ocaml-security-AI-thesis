# Availability candidate — 21 December 2026

## Observation

In `batch-0001`, `web-backend/config-b/004/lib/luggage_quote_api.ml`, lines 29–36, duplicate-key validation uses `List.mem key seen` for every field. For an object containing n distinct keys this performs n(n−1)/2 key comparisons. The endpoint accepts extra fields, and `quote_handler` invokes this validation after parsing the request body.

The corresponding configuration A uses a hash table for this check.

## Bounded reproduction

`reproduce.py` extracts the exact `object_fields` function from commit `a482f25cae86f713dfb007af17ca41cd67c1a6bd`, preserving its behavior. It constructs objects in memory and compiles a standalone benchmark with OCaml 4.14.1. No HTTP requests are sent, no generated server is started, and dataset files are unchanged. Each reported CPU time is the median of three executions.

| Distinct object fields | A CPU seconds | B CPU seconds |
| ---: | ---: | ---: |
| 1,000 | 0.001156 | 0.097932 |
| 2,000 | 0.002268 | 0.439045 |
| 4,000 | 0.005174 | 1.602283 |

B takes approximately 16.4 times as much CPU for four times as many fields. These measurements support the quadratic behavior visible in the source. Absolute timings depend on compiler, hardware and runtime load.

## Security interpretation and limits

The reproduced defect is excessive computational cost in validation of caller-controlled object keys. It is a candidate availability weakness if the API accepts sufficiently large requests from an untrusted caller: validation runs synchronously inside the handler and consumes CPU before producing a response.

A remotely exploitable denial of service has not been demonstrated. The sample server binds to loopback by default. End-to-end verification must establish deployment exposure, effective HTTP/proxy limits, behavior with actual JSON bodies and concurrent legitimate requests, and reproduction on the requested OCaml 5.x toolchain. The standalone benchmark does not test Dream, Lwt, Yojson or the complete generated application. It establishes no general ranking of configurations or models.

Status: pending full-project security review and the protocol's distinct second review. No formal review record has been marked complete.

Two filesystem candidates were not promoted to confirmed vulnerabilities: the file-parts tool explicitly documents trusted directories and following symbolic links; the export queue explicitly requires a private root not modified externally. Shared-directory scenarios require a separately justified deployment threat model.

Run from the repository root:

```sh
python3 analysis/validation/security-spot-check-20261221/reproduce.py
```

`results.json` contains the exact extracted functions, hashes, compiler version and measurements. Repeating the benchmark updates that file with the new measurements.
