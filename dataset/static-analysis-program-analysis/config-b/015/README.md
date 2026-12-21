# Symbol index

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; there are no external OCaml library dependencies.

Run the example with `dune exec ./example.exe`.

Module names, declaration IDs, and reference IDs must be unique in the project; scope IDs are unique within each module. Scope trees, declaration scopes, reference scopes, and local export IDs are assumed coherent. Updates require Add to name an absent module, and Replace and Remove to name an existing module. Invalid operations and unknown declaration IDs in rename previews raise `Invalid_argument`.

All exposed lists are sorted deterministically. Candidate IDs and uses are sorted and deduplicated. A reference or export change uses `None` for an item absent from that version; an existing export with no candidates is represented by `Some []`. Diagnostics are emitted for each import or reexport whose source currently supplies no candidates, including a missing source module. Duplicate input imports or exports can therefore produce duplicate diagnostics.
