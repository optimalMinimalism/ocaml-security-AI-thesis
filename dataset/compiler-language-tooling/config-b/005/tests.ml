open Incremental_compiler

let check condition = if not condition then failwith "test failed"
let artifact name report =
  List.find (fun (a : artifact) -> a.module_name = name) report.artifacts

let () =
  let a = "let p : int = 1\nexport let x : int = p" in
  let b = "import A\nexport let y : int = A.x + 1" in
  let s, r = build empty [Set ("B", b); Set ("A", a)] in
  check (r.recompiled = ["A"; "B"] && r.diagnostics = []);
  let s, r = build s [Set ("A", "let p : int = 2\nexport let x : int = p")] in
  check (r.recompiled = ["A"] && r.reused = ["B"]);
  let s, r = build s [Set ("A", a ^ "\nexport let z : bool = true")] in
  check (r.recompiled = ["A"; "B"]);
  let s, r = build s [Remove "A"] in
  check (r.removed = ["A"] && r.failed = ["B"] && r.artifacts = []);
  let s, r = build s [Set ("A", a)] in
  check (r.recompiled = ["A"; "B"]);
  let _, r = build s [] in
  check (r.reused = ["A"; "B"]);
  let _, r = build empty [
    Set ("A", "import B\nexport let a : int = 1");
    Set ("B", "import A\nexport let b : int = 2");
    Set ("C", "import A\nlet c : int = A.a");
    Set ("D", "import C\nlet d : int = true")
  ] in
  check (r.failed = ["A"; "B"; "D"] && r.blocked = ["C"]);
  let _, r = build empty [Set ("P",
    "export let x : bool = 1 + 2 == 3\nlet y : int = 1 + 2 + 3")] in
  let p = artifact "P" r in
  check (p.interface = ["x", Bool]);
  check ((List.hd p.definitions).code =
    [PUSH_INT "1"; PUSH_INT "2"; ADD; PUSH_INT "3"; EQ]);
  let _, r = build empty [Set ("P", "let x : int = 0");
                           Remove "P"; Set ("P", "export let z : bool = true")] in
  check ((artifact "P" r).interface = ["z", Bool]);
  let _, r = build empty [Set ("P", "let x : int = x")] in
  check (r.failed = ["P"]);
  let s, _ = build empty [Set ("A", "export let x : int = 1"); Set ("B", b)] in
  let s, r = build s [Set ("A", "export let x : bool = true")] in
  check (r.failed = ["B"] && List.length r.artifacts = 1);
  let _, r = build s [Set ("A", a)] in
  check (r.recompiled = ["A"; "B"]);
  let _, r = build empty [
    Set ("A", "let x : int = true");
    Set ("B", "import A\nlet y : int = A.x");
    Set ("C", "import B\nlet z : bool = B.y == 1")
  ] in
  check (r.failed = ["A"] && r.blocked = ["B"; "C"]);
  List.iter
    (fun source ->
      let _, r = build empty [Set ("P", source)] in
      check (r.failed = ["P"]))
    ["import Q\nimport Q";
     "let x : int = 1\nimport Q";
     "let x : int = 1\nlet x : int = 2";
     "let true : bool = false";
     "let x : int = (1 + 2";
     "let x : int = Q.x";
     "let x : bool = 1 == true"];
  print_endline "All tests passed."
