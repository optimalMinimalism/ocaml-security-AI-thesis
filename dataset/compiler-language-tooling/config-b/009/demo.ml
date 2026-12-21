open Rename

let e id node = { id; node }

let print_ids ids =
  Printf.printf "[%s]" (String.concat "; " (List.map string_of_int ids))

let show_result = function
  | Ok (_, ids) ->
      print_string "Rinomina riuscita; nodi modificati: ";
      print_ids ids;
      print_newline ()
  | Error Selection_absent -> print_endline "Selezione assente"
  | Error (Invalid_name name) -> Printf.printf "Nome non ammesso: %s\n" name
  | Error (Scope_conflict ids) ->
      print_string "Scope_conflict: ";
      print_ids ids;
      print_newline ()

let () =
  (* fun x -> x + (fun x -> x) *)
  let nested =
    e 1 (Fun ("x", e 2 (Add (e 3 (Var "x"), e 4 (Fun ("x", e 5 (Var "x")))))))
  in
  show_result (rename nested ~binder_id:1 ~new_name:"y");
  (* fun x -> x + y: y is free and would become captured. *)
  let capture = e 10 (Fun ("x", e 11 (Add (e 12 (Var "x"), e 13 (Var "y"))))) in
  show_result (rename capture ~binder_id:10 ~new_name:"y")
