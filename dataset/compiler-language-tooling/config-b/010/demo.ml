open Incremental_compiler

let names xs = if xs = [] then "-" else String.concat ", " xs
let show label r =
  Printf.printf "\n%s\n  recompiled: %s\n  reused: %s\n  failed: %s\n  blocked: %s\n  removed: %s\n  artifacts: %s\n"
    label (names r.recompiled) (names r.reused) (names r.failed)
    (names r.blocked) (names r.removed) (names (List.map fst r.artifacts));
  List.iter (fun d -> Printf.printf "  %s:%d: %s\n" d.module_name d.line d.message) r.diagnostics

let () =
  let a1 = "let private_value : int = 1\nexport let value : int = private_value\n" in
  let a2 = "let private_value : int = 2\nexport let value : int = private_value\n" in
  let a3 = "let private_value : int = 2\nexport let value : int = private_value\nexport let flag : bool = true\n" in
  let b = "import A\nexport let result : int = A.value + 1\n" in
  let s,r = build empty [Set ("A",a1); Set ("B",b)] in show "initial" r;
  let s,r = build s [Set ("A",a2)] in show "private change" r;
  let s,r = build s [Set ("A",a3)] in show "interface change" r;
  let s,r = build s [Remove "A"] in show "remove A" r;
  let _,r = build s [Set ("A",a3)] in show "restore A" r
