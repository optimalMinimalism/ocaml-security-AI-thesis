# Release switch

Requires OCaml 5.x, dune >= 3.8, Lwt and lwt.unix. Build with `dune build`. Install dependencies, for example, with `opam install dune lwt`.

The manager is single-process and assumes nobody else changes `current`. The initially active PID must identify the service, and PID reuse must not occur during the operation. For reliable termination detection it should be a child of the publishing process; a non-child zombie may remain visible until its parent reaps it. Commands must not create descendants. Use absolute executable paths (the demo converts them), and create the log directory beforehand. Each invocation writes command stdout and stderr to uniquely created files; events identify those paths. The returned service keeps its file descriptors and can continue writing after `publish` returns. Log files are not deleted by the component. `current_target` is the literal link target, or `None` if it cannot be read. Verification deadlines cover each running check; stopping a timed-out check can additionally take the configured shutdown grace period.

Examples (run from the project directory; ports must be free). The demo process starts with an externally launched service, and reports the PID of the new service. Clean up that PID after inspecting the result.

```sh
dune build
mkdir -p example/old example/new logs
ln -sfn "$PWD/example/old" example/current
_build/default/service.exe "$PWD/example/old" 18080 >logs/old.out 2>logs/old.err &
old=$!
sleep 0.2
_build/default/demo.exe example/current "$old" example/new \
  _build/default/prepare.exe _build/default/service.exe _build/default/check.exe 18080 18081
```

For rollback, stop the service PID printed by the first run, reset the link, and start a fresh old service. The marker makes only the candidate fail on the main port; its trial still succeeds.

```sh
# Replace PID_FROM_FIRST_RUN with the PID printed above.
kill PID_FROM_FIRST_RUN
ln -sfn "$PWD/example/old" example/current
touch example/new/fail-18080
_build/default/service.exe "$PWD/example/old" 18080 >logs/old2.out 2>logs/old2.err &
old=$!
sleep 0.2
_build/default/demo.exe example/current "$old" example/new \
  _build/default/prepare.exe _build/default/service.exe _build/default/check.exe 18080 18081
# Stop the reported restored PID when finished.
```
