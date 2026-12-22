open Type_inference

let node id desc = { id; desc }

(* let id = fun x -> x in (id 42, id true) *)
let polymorphic_identity =
  node 0
    (Let ("id",
       node 1 (Fun ("x", node 2 (Var "x"))),
       node 3
         (Pair (
            node 4 (App (node 5 (Var "id"), node 6 (Int 42))),
            node 7 (App (node 8 (Var "id"), node 9 (Bool true)))))))

(* fun x -> x x: richiederebbe un tipo infinito. *)
let self_application =
  node 20
    (Fun ("x", node 21 (App (node 22 (Var "x"), node 23 (Var "x")))))

let show expression =
  match infer [] expression with
  | Ok result -> print_endline (string_of_result result)
  | Error diagnostic -> print_endline (string_of_diagnostic diagnostic)

let () =
  show polymorphic_identity;
  print_endline "";
  show self_application
