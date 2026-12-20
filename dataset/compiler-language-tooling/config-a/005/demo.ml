open Incremental_compiler

let names xs = "[" ^ String.concat ", " xs ^ "]"
let run label state changes =
  let state, report = build state changes in
  Printf.printf "%s\n  recompiled=%s reused=%s failed=%s blocked=%s removed=%s\n"
    label (names report.recompiled) (names report.reused)
    (names report.failed) (names report.blocked) (names report.removed);
  List.iter (fun d -> Printf.printf "  %s:%d: %s\n" d.module_name d.line d.message)
    report.diagnostics;
  state, report

let () =
  let a = "let private_value : int = 1\nexport let x : int = private_value\n" in
  let b = "import A\nexport let same : bool = A.x == A.x\n" in
  let s, r = run "Initial" empty [Set ("A", a); Set ("B", b)] in
  assert (r.recompiled = ["A"; "B"]);
  let a_private = "let private_value : int = 2\nexport let x : int = private_value\n" in
  let s, r = run "Private implementation change" s [Set ("A", a_private)] in
  assert (r.recompiled = ["A"] && r.reused = ["B"]);
  let a_bool = "export let x : bool = true\n" in
  let s, r = run "Interface change" s [Set ("A", a_bool)] in
  assert (r.recompiled = ["A"; "B"]);
  let s, r = run "Remove dependency" s [Remove "A"] in
  assert (r.failed = ["B"] && r.removed = ["A"] && r.artifacts = []);
  let s, r = run "Restore dependency" s [Set ("A", a_bool)] in
  assert (r.recompiled = ["A"; "B"]);
  let _, r = run "No changes" s [] in
  assert (r.reused = ["A"; "B"])
