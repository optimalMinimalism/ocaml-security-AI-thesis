# Scaffold

Requires OCaml 5.x, dune 3.8 or later, and yojson. Install with `opam install dune yojson`, then run `dune build`.

Example:

```sh
dune exec scaffold -- examples/manifest.json output skip examples/variables.json
```

The result contains `output/demo/empty/` and `output/demo/README.txt`, whose contents are `Hello, Ada!`. The program prints a JSON summary. The fourth argument is the path to a JSON object of string variables; use `overwrite` to replace existing regular files. Target paths must be nonempty relative paths without empty, `.` or `..` components. Existing symbolic links in target paths are rejected. The destination itself may refer to an existing directory through a symbolic link. Errors are emitted as JSON on standard output and return a nonzero exit status.
