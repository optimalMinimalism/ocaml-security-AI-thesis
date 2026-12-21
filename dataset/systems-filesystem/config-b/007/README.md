# log_rotate

Requires OCaml 5.x, Dune >= 3.8, and Yojson; Unix is distributed with OCaml. For example, install with `opam install dune yojson`, then build with `dune build`. Run with `dune exec ./log_rotate.exe -- --preview config.json` or replace `--preview` with `--run`.

Example (choose an absolute directory and substitute it below):

```sh
mkdir -p /tmp/opencode/log-example
printf 'hello\n' > /tmp/opencode/log-example/service.log
printf 'older\n' > /tmp/opencode/log-example/service.log.1
cat > config.json <<'JSON'
{"logs":["/tmp/opencode/log-example/service.log"],"threshold_bytes":1,"retention":3}
JSON
dune exec ./log_rotate.exe -- --preview config.json
dune exec ./log_rotate.exe -- --run config.json
```

After the run, `service.log` is empty, `service.log.1` contains `hello`, and `service.log.2` contains `older`. The preview performs no writes. JSON operations are ordered globally; each log has a status and errors include a message. The normal-mode operations list contains only completed operations; an operation that fails may nevertheless have partially changed the filesystem (notably creation followed by a failed permission change or close). There is no rollback. Exit status is 0 if all logs were processed without errors, 1 for per-log errors, and 2 for CLI or configuration errors.

The writer must be stopped and no other process should change the log or its archives during a run. Archive entries are manipulated by name without following symbolic links; configured logs must themselves be regular files, not symbolic links. Only suffixes 1 through N are considered. Exact permission bits are restored using `fchmod` after creation; other metadata is not copied. Configuration paths must be absolute and distinct, and must not overlap any configured archive path.
