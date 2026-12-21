# Syslog RFC 5424

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; no external libraries are required.

Run the example with `dune exec ./main.exe`. It parses two structured-data elements, including a parameter whose quotes are escaped as `\"` on the wire. Offsets count bytes from zero. The timestamp is retained as text. Parameter values and MSG are returned as byte strings; the parser does not validate UTF-8 encoding.
