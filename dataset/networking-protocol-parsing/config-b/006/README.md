# DNS questions

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; there are no external OCaml library dependencies.

Run the minimal example with:

```sh
dune exec ./example.exe
```

Expected output:

```text
example.org
```

`Dns_questions.parse` reads the header and question section only. Labels preserve their original bytes; an empty label list represents the root. Errors report a message-relative offset and a structured reason.
