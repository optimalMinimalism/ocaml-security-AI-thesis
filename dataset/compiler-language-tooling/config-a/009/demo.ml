open Rename

let e id node = { id; node }
let show_ids ids = String.concat ", " (List.map string_of_int ids)

let show_result = function
  | Ok (_, ids) -> Printf.printf "Modificati: [%s]\n" (show_ids ids)
  | Error Selection_absent -> print_endline "Selezione assente"
  | Error (Invalid_name name) -> Printf.printf "Nome non ammesso: %s\n" name
  | Error (Scope_conflict ids) ->
      Printf.printf "Scope_conflict: [%s]\n" (show_ids ids)

let () =
  (* fun x -> x + (fun x -> x): solo il riferimento 2 cambia. *)
  let nested =
    e 1 (Fun ("x", e 3 (Add (e 2 (Var "x"),
                                  e 4 (Fun ("x", e 5 (Var "x")))))))
  in
  show_result (rename nested ~binder_id:1 ~new_name:"y");
  (* fun x -> x + y: rinominare x in y catturerebbe il riferimento 13. *)
  let conflict =
    e 10 (Fun ("x", e 11 (Add (e 12 (Var "x"), e 13 (Var "y")))))
  in
  show_result (rename conflict ~binder_id:10 ~new_name:"y")
