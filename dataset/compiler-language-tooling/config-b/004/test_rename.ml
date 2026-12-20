open Rename

let e id node = { id; node }
let check condition = if not condition then failwith "Test fallito"

let () =
  let nested =
    e 1 (Let ("x", e 2 (Var "x"),
      e 3 (Add (e 4 (Var "x"), e 5 (Fun ("x", e 6 (Var "x")))))))
  in
  let expected =
    e 1 (Let ("z", e 2 (Var "x"),
      e 3 (Add (e 4 (Var "z"), e 5 (Fun ("x", e 6 (Var "x")))))))
  in
  check (rename nested ~binder_id:1 ~new_name:"z" = Ok (expected, [1; 4]));
  (match rename nested ~binder_id:1 ~new_name:"x" with
   | Ok (tree, []) -> check (tree == nested)
   | _ -> failwith "Rinomina identica");
  check (rename nested ~binder_id:4 ~new_name:"z" = Error Selection_absent);
  check (rename nested ~binder_id:999 ~new_name:"z" = Error Selection_absent);
  List.iter
    (fun name ->
      check (rename nested ~binder_id:1 ~new_name:name = Error (Invalid_name name)))
    [""; "let"; "in"; "fun"; "X"; "0x"; "a-b"; "a b"];
  List.iter
    (fun name ->
      match rename nested ~binder_id:1 ~new_name:name with
      | Ok _ -> ()
      | Error _ -> failwith "Nome valido rifiutato")
    ["_"; "_X0"; "aB_9"; "letter"];
  let free_capture =
    e 10 (Fun ("x", e 11 (Add (e 12 (Var "y"), e 13 (Var "y")))))
  in
  check (rename free_capture ~binder_id:10 ~new_name:"y"
         = Error (Scope_conflict [12; 13]));
  let inner_capture = e 20 (Fun ("x", e 21 (Fun ("y", e 22 (Var "x"))))) in
  check (rename inner_capture ~binder_id:20 ~new_name:"y"
         = Error (Scope_conflict [22]));
  let outer_capture = e 30 (Fun ("y", e 31 (Fun ("x", e 32 (Var "y"))))) in
  check (rename outer_capture ~binder_id:31 ~new_name:"y"
         = Error (Scope_conflict [32]));
  let nonrecursive =
    e 40 (Fun ("x", e 41 (Let ("x", e 42 (Var "x"), e 43 (Var "x")))))
  in
  let expected =
    e 40 (Fun ("z", e 41 (Let ("x", e 42 (Var "z"), e 43 (Var "x")))))
  in
  check (rename nonrecursive ~binder_id:40 ~new_name:"z"
         = Ok (expected, [40; 42]));
  let safe_shadow = e 50 (Fun ("y", e 51 (Fun ("x", e 52 (Var "x"))))) in
  let expected = e 50 (Fun ("y", e 51 (Fun ("y", e 52 (Var "y"))))) in
  check (rename safe_shadow ~binder_id:51 ~new_name:"y"
         = Ok (expected, [51; 52]));
  let application = e 60 (Fun ("x", e 61 (Apply (e 62 (Var "x"), e 63 (Int 0))))) in
  let expected = e 60 (Fun ("z", e 61 (Apply (e 62 (Var "z"), e 63 (Int 0))))) in
  check (rename application ~binder_id:60 ~new_name:"z"
         = Ok (expected, [60; 62]));
  print_endline "Test superati."
