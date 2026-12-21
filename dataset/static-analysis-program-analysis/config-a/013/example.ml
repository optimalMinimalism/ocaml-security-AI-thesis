open Type_inference

let node id desc = { id; desc }

let identity_example =
  node 1 (Let ("id", node 2 (Fun ("x", node 3 (Var "x"))),
    node 4 (Pair (node 5 (App (node 6 (Var "id"), node 7 (Int 42))),
                  node 8 (App (node 9 (Var "id"), node 10 (Bool true)))))))

let occurs_example =
  node 11 (Fun ("x", node 12 (App (node 13 (Var "x"), node 14 (Var "x")))))

let show expr =
  match infer [] expr with
  | Ok result -> print_endline (format_result result)
  | Error { node_id; reason } -> Printf.printf "node %d: %s\n" node_id reason

let () = show identity_example; show occurs_example
