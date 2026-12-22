open Type_inference

let n id desc = { id; desc }
let success env e =
  match infer env e with
  | Ok r -> r
  | Error d -> failwith (string_of_diagnostic d)

let error_at env id e =
  match infer env e with
  | Error d -> assert (d.node_id = id); d
  | Ok _ -> failwith "Era atteso un errore"

let () =
  let identity = n 1 (Fun ("x", n 2 (Var "x"))) in
  let expression =
    n 0 (Let ("id", identity,
      n 3 (Pair (
        n 4 (App (n 5 (Var "id"), n 6 (Int 1))),
        n 7 (App (n 8 (Var "id"), n 9 (Bool false)))))))
  in
  let r = success [] expression in
  assert (r.principal = TProduct (TInt, TBool));
  assert (IntMap.cardinal r.node_types = 10);
  assert (IntMap.find 1 r.node_types = TArrow (TVar 0, TVar 0));
  assert (IntMap.find 5 r.node_types = TArrow (TInt, TInt));
  assert (IntMap.find 8 r.node_types = TArrow (TBool, TBool));
  assert (r = success [] expression);

  let applied = n 10 (App (identity, n 11 (Int 2))) in
  let r = success [] applied in
  assert (r.principal = TInt);
  assert (IntMap.find 1 r.node_types = TArrow (TInt, TInt));
  assert (IntMap.find 2 r.node_types = TInt);

  let self = n 20 (Fun ("x", n 21 (App (n 22 (Var "x"), n 23 (Var "x"))))) in
  let d = error_at [] 21 self in
  assert (String.starts_with ~prefix:"Controllo delle occorrenze" d.reason);

  ignore (error_at [] 30 (n 31 (Pair (n 30 (Var "left"), n 32 (Var "right")))));
  ignore (error_at [] 40
    (n 40 (If (n 41 (Int 0), n 42 (Var "missing"), n 43 (Bool true)))));
  ignore (error_at [] 50
    (n 50 (If (n 51 (Bool true), n 52 (Int 0), n 53 (Bool false)))));
  assert ((success []
    (n 54 (If (n 55 (Bool true), n 56 (Int 0), n 57 (Int 1))))).principal = TInt);

  (* I parametri lambda non vengono generalizzati da un let alias. *)
  let mono = n 60 (Fun ("f",
    n 61 (Let ("g", n 62 (Var "f"),
      n 63 (Pair (
        n 64 (App (n 65 (Var "g"), n 66 (Int 1))),
        n 67 (App (n 68 (Var "g"), n 69 (Bool true))))))))) in
  ignore (error_at [] 67 mono);

  let env = ["id", { quantified = [100]; body = TArrow (TVar 100, TVar 100) }] in
  let r = success env
    (n 70 (Pair (
      n 71 (App (n 72 (Var "id"), n 73 (Int 1))),
      n 74 (App (n 75 (Var "id"), n 76 (Bool true)))))) in
  assert (r.principal = TProduct (TInt, TBool));

  (* La sostituzione nell'ambiente impedisce generalizzazioni indebite. *)
  let env = ["f", { quantified = []; body = TVar 900 }] in
  let expr = n 80 (Let ("g", n 81 (Var "f"),
    n 82 (Pair (
      n 83 (App (n 84 (Var "g"), n 85 (Int 1))),
      n 86 (App (n 87 (Var "f"), n 88 (Bool true))))))) in
  ignore (error_at env 86 expr);

  (* Principale prima dei nodi, indipendentemente dagli ID e dai fresh ID. *)
  let expr = n 100 (Let ("unused", n 1 (Fun ("x", n 2 (Var "x"))),
    n 90 (Fun ("y", n 91 (Var "y"))))) in
  let r = success [] expr in
  assert (r.principal = TArrow (TVar 0, TVar 0));
  assert (IntMap.find 1 r.node_types = TArrow (TVar 1, TVar 1));
  assert (string_of_type (TArrow (TVar 0, TProduct (TVar 1, TVar 26))) =
          "'a -> 'b * 'a1");
  print_endline "Test superati."
