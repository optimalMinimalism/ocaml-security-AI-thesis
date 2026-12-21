# Type inference

Requirements: OCaml 5.x and Dune 3.x. Only the OCaml standard library is used; there are no external OCaml library dependencies.

Run the example with `dune exec ./example.exe`. The first expression has principal type `int * bool`; the second reports an occurs-check error at node 11.

AST node identifiers must be unique. Environment bindings are searched from left to right. Free type variables in environment schemes are monomorphic and shared by identifier. Incompatibilities are reported at the construct imposing the constraint (application or conditional); unbound variables are reported at their variable node. The condition constraint is checked before visiting the branches. Types are normalized together so that equal variable identifiers retain the same printed name across the result.
