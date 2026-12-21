# Rename plan

Requires OCaml 5.x, Dune 3.x, and the OCaml Unix library (distributed with OCaml). No external OCaml libraries are needed.

Build with `dune build`. The example swaps two regular files:

```sh
mkdir -p demo
printf 'first\n' > demo/a.txt
printf 'second\n' > demo/b.txt
dune exec ./example.exe -- preview demo
dune exec ./example.exe -- execute demo
cat demo/a.txt demo/b.txt
```

Preparation validates the complete mapping and returns a plan without modifying the directory. All moving documents first receive distinct intermediate names; final assignments follow, then unchanged operations are recorded. An execution report includes the completed operations and all document positions. Failures do not trigger rollback. Prepare a new plan rather than executing the same plan twice. The directory must not be modified concurrently from preparation through execution; intermediate names are not reserved on disk. A directory path that is itself a symbolic link is rejected.
