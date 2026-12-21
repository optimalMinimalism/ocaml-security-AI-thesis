# Demo

Requires OCaml 5, dune, Lwt and lwt.unix. For example: `opam install dune lwt` and `dune build`.

Run from the project directory in a shell. The service and log directories are local demonstration data; ports 18080 and 18081 must be free.

```sh
mkdir -p example/old example/new logs
ln -s old example/current
_build/default/service.exe "$PWD/example/old" 18080 &
old_pid=$!
_build/default/demo.exe example/current "$old_pid" example/new _build/default/service.exe _build/default/prepare.exe _build/default/check.exe
```

The report prints the new process ID. Stop that process before running the next example. Reset `example/current` to point to `old` and start the old service again:

```sh
kill NEW_PID
ln -sfn old example/current
touch example/new/fail-18080
_build/default/service.exe "$PWD/example/old" 18080 &
old_pid=$!
_build/default/demo.exe example/current "$old_pid" example/new _build/default/service.exe _build/default/prepare.exe _build/default/check.exe
```

The candidate starts on the test port, fails on the main port, and the previous release is restarted. Stop the reported process when finished. Each process has separate stdout and stderr files in `logs`; paths appear in the event log. The active service keeps writing to its files after `publish` returns. The caller must ensure that the supplied active PID identifies the intended service and arrange its eventual cleanup.
