open Incremental_compiler

let show label report =
  let names xs = String.concat ", " xs in
  Printf.printf "%s\n  recompiled: %s\n  reused: %s\n  failed: %s\n  blocked: %s\n  removed: %s\n"
    label (names report.recompiled) (names report.reused) (names report.failed)
    (names report.blocked) (names report.removed);
  List.iter (fun d -> Printf.printf "  %s:%d: %s\n" d.module_name d.line d.message) report.diagnostics

let () =
  let a value extra = "export let x : int = 1\nlet private_value : int = " ^ value ^ "\n" ^ extra in
  let b = "import A\nexport let result : int = A.x + 1\n" in
  let state, report = build empty [Set ("A", a "1" ""); Set ("B", b)] in
  show "initial" report;
  let state, report = build state [Set ("A", a "2" "")] in
  show "private change" report;
  let state, report = build state [Set ("A", a "2" "export let flag : bool = true\n")] in
  show "interface change" report;
  let state, report = build state [Remove "A"] in
  show "removal" report;
  let _, report = build state [Set ("A", a "2" "export let flag : bool = true\n")] in
  show "restoration" report
