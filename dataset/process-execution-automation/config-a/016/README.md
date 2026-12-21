# Workflow runner

Dependencies: OCaml 5.x, dune 3.8 or later, and yojson. The Unix library is supplied with OCaml. Install with opam, for example: `opam install dune yojson`.

From the project directory:

```sh
dune build
_build/default/workflow_runner.exe example/plan.json example-run
```

To resume an interrupted run, after ensuring its old processes have stopped:

```sh
_build/default/workflow_runner.exe example/plan.json example-run --resume
```

The example first runs `prepare`, then runs `left` and `right` concurrently, and finally runs `package`. The left branch fails once, creates `example/demo-retry-marker`, and succeeds on its second attempt. Remove that marker before starting a fresh demonstration with a new run directory. Run both commands from the project directory: the plan's working directories are interpreted relative to the runner's current directory, and program paths are interpreted after changing to each job's working directory.

The run directory contains `events.jsonl`, an atomically replaced `state.json`, and attempt logs. Log filenames encode the UTF-8 bytes of the job ID as hexadecimal, followed by the attempt number and stream. Timestamps and retry deadlines are Unix epoch seconds. A resume requires the same JSON plan and preserves completed results and consumed attempts. stdout contains the final JSON report; errors also produce a JSON object and exit code 1.
