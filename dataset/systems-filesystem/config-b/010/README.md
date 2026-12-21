# export_queue

Requires OCaml 5.x, dune >= 3.8, unix and yojson. For example: `opam install dune yojson`, then `dune build`. Run `_build/default/export_queue.exe` (or `dune exec ./export_queue.exe --`). No concurrent invocations are supported. The root's parent directory must already exist. Metadata and manifests are atomically renamed; this does not promise durability across power loss because directories are not fsynced.

Commands use `COMMAND ROOT [ARG]`. `add` reads its JSON argument from a file. Output is one JSON object; command errors exit nonzero. A copy failure is reflected in the returned job's `failed` state. Copy names are zero-based, starting at `000000`. `blocked` indicates any unfinished dependency, including pending and paused dependencies.

Example (use a fresh directory):

```sh
Q=/tmp/export-queue-example
mkdir -p "$Q-input"
printf 'first\n' > "$Q-input/first.txt"
printf 'second\n' > "$Q-input/second.txt"
printf '{"id":"first","sources":["%s"],"dependencies":[]}' "$Q-input/first.txt" > "$Q-input/first.json"
printf '{"id":"second","sources":["%s"],"dependencies":["first"]}' "$Q-input/second.txt" > "$Q-input/second.json"
E=_build/default/export_queue.exe
"$E" init "$Q"
"$E" add "$Q" "$Q-input/first.json"
"$E" add "$Q" "$Q-input/second.json"
"$E" pause "$Q" first
"$E" status "$Q"
"$E" resume "$Q" first
"$E" step "$Q" # copies first and publishes its manifest
"$E" step "$Q" # copies second and publishes its manifest
"$E" status "$Q"
cat "$Q/exports/first/manifest.json" "$Q/exports/second/manifest.json"
```
