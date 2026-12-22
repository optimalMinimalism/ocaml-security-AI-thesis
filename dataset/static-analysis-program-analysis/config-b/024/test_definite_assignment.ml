open Definite_assignment

let set = String_set.of_list
let block id instructions terminator = { id; instructions; terminator }
let diagnostic block position variable = { block; position; variable }

let () =
  (* A back edge to the entry must not override its external predecessor.
     Reads in an assignment occur before its destination is added. *)
  let result = analyze {
    variables = ["x"; "y"];
    initialized = ["y"];
    entry = "entry";
    blocks = [
      block "entry" [Assign ("x", Add (Var "x", Var "x"))]
        (Branch (Var "y", "entry", "exit"));
      block "exit" [] (Return (Some (Var "x")));
      block "dead" [Print (Var "x")] (Return None);
    ];
  } in
  assert (String_set.equal result.reachable (set ["entry"; "exit"]));
  assert (not (String_map.mem "dead" result.facts));
  let entry = String_map.find "entry" result.facts in
  assert (String_set.equal entry.assigned_in (set ["y"]));
  assert (String_set.equal entry.assigned_out (set ["x"; "y"]));
  assert (result.diagnostics = [diagnostic "entry" 0 "x"]);

  (* Intersections, cyclic propagation, terminators, and diagnostic ordering. *)
  let result = analyze {
    variables = ["c"; "x"; "z"];
    initialized = ["c"];
    entry = "start";
    blocks = [
      block "start" [] (Branch (Var "c", "left", "right"));
      block "left" [Assign ("x", Int 1)] (Jump "loop");
      block "right" [] (Jump "loop");
      block "loop" [Print (Add (Var "z", Add (Var "x", Var "z"))) ]
        (Branch (Var "c", "loop", "exit"));
      block "exit" [Print (Int 0)] (Return (Some (Var "x")));
    ];
  } in
  let loop = String_map.find "loop" result.facts in
  assert (String_set.equal loop.assigned_in (set ["c"]));
  assert (String_set.equal loop.assigned_out (set ["c"]));
  assert (result.diagnostics = [
    diagnostic "exit" 1 "x";
    diagnostic "loop" 0 "x";
    diagnostic "loop" 0 "z";
  ]);

  (* Facts established before a loop survive its back edge. *)
  let result = analyze {
    variables = ["x"];
    initialized = [];
    entry = "start";
    blocks = [
      block "start" [Assign ("x", Int 1)] (Jump "loop");
      block "loop" [Print (Var "x")] (Jump "loop");
    ];
  } in
  assert (result.diagnostics = []);
  assert (String_set.equal
    (String_map.find "loop" result.facts).assigned_in (set ["x"]));
  print_endline "Test superati."
