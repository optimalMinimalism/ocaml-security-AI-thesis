open Type_inference

let node id node = { id; node }

(* let id = fun x -> x in (id 42, id true) *)
let polymorphic_identity =
  node 0
    (Let
       ("id",
        node 1 (Fun ("x", node 2 (Var "x"))),
        node 3
          (Pair
             (node 4 (App (node 5 (Var "id"), node 6 (Int 42))),
              node 7 (App (node 8 (Var "id"), node 9 (Bool true)))))))

(* fun x -> x x: richiederebbe un tipo infinito per x. *)
let infinite_type =
  node 10
    (Fun
       ("x", node 11 (App (node 12 (Var "x"), node 13 (Var "x")))))

let show expression =
  match infer String_map.empty expression with
  | Error diagnostic -> print_endline (string_of_diagnostic diagnostic)
  | Ok result ->
      Printf.printf "Tipo principale: %s\n"
        (string_of_typ result.principal_type);
      Int_map.iter
        (fun id ty -> Printf.printf "  nodo %d: %s\n" id (string_of_typ ty))
        result.node_types

let () =
  show polymorphic_identity;
  show infinite_type
