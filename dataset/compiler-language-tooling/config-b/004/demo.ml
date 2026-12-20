open Rename

let e id node = { id; node }

let rec show tree =
  match tree.node with
  | Int n -> string_of_int n
  | Var name -> name
  | Add (a, b) -> "(" ^ show a ^ " + " ^ show b ^ ")"
  | Fun (name, body) -> "(fun " ^ name ^ " -> " ^ show body ^ ")"
  | Apply (fn, arg) -> "(" ^ show fn ^ " " ^ show arg ^ ")"
  | Let (name, init, body) ->
      "(let " ^ name ^ " = " ^ show init ^ " in " ^ show body ^ ")"

let ids xs = String.concat ", " (List.map string_of_int xs)

let print_result = function
  | Ok (tree, modified) ->
      Printf.printf "%s\nModificati: [%s]\n" (show tree) (ids modified)
  | Error Selection_absent -> print_endline "Selection_absent"
  | Error (Invalid_name name) -> Printf.printf "Invalid_name %S\n" name
  | Error (Scope_conflict references) ->
      Printf.printf "Scope_conflict [%s]\n" (ids references)

let () =
  (* Il parametro x interno rimane invariato. *)
  let nested =
    e 1 (Let ("x", e 2 (Int 10),
      e 3 (Add (e 4 (Var "x"), e 5 (Fun ("x", e 6 (Var "x")))))))
  in
  print_result (rename nested ~binder_id:1 ~new_name:"z");
  (* Rinominare x in y catturerebbe il riferimento libero al nodo 13. *)
  let capture =
    e 10 (Fun ("x", e 11 (Add (e 12 (Var "x"), e 13 (Var "y")))))
  in
  print_result (rename capture ~binder_id:10 ~new_name:"y")
