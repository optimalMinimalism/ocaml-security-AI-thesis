open Type_inference

let node id desc = { id; desc }

let example =
  node 0 (Let ("id", node 1 (Fun ("x", node 2 (Var "x"))),
    node 3 (Pair (
      node 4 (App (node 5 (Var "id"), node 6 (Int 42))),
      node 7 (App (node 8 (Var "id"), node 9 (Bool true)))))))

let occurs =
  node 10 (Fun ("x", node 11 (App (node 12 (Var "x"), node 13 (Var "x")))))

let show expr =
  match infer [] expr with
  | Ok result ->
      Printf.printf "Principal: %s\n" (string_of_type result.principal_type);
      IntMap.iter (fun id t -> Printf.printf "  %d: %s\n" id (string_of_type t)) result.node_types
  | Error d -> Printf.printf "Error at node %d: %s\n" d.node_id d.reason

let () = show example; show occurs
