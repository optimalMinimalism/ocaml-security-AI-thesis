open Incremental_compiler

let show label report =
  let names xs = "[" ^ String.concat ", " xs ^ "]" in
  Printf.printf "%s\n  recompiled=%s reused=%s blocked=%s failed=%s removed=%s\n"
    label (names report.recompiled) (names report.reused)
    (names report.blocked) (names report.failed) (names report.removed);
  List.iter
    (fun (d : diagnostic) ->
      Printf.printf "  %s:%d: %s\n" d.module_name d.line d.message)
    report.diagnostics

let () =
  let a1 = "let private_value : int = 1\nexport let x : int = private_value\n" in
  let a2 = "let private_value : int = 2\nexport let x : int = private_value\n" in
  let a3 = a2 ^ "export let flag : bool = true\n" in
  let b = "import A\nexport let answer : int = A.x + 1\n" in
  let s1, r1 = build empty [Set ("A", a1); Set ("B", b)] in
  show "Initial" r1;
  let s2, r2 = build s1 [Set ("A", a2)] in
  show "Private implementation change" r2;
  let s3, r3 = build s2 [Set ("A", a3)] in
  show "Interface change (new export)" r3;
  let s4, r4 = build s3 [Remove "A"] in
  show "Remove dependency" r4;
  let _, r5 = build s4 [Set ("A", a3)] in
  show "Restore dependency" r5
