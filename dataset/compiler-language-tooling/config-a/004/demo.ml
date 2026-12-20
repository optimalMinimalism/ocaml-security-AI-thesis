open Rename

let e id node = { id; node }

let ids_text ids =
  "[" ^ String.concat "; " (List.map string_of_int ids) ^ "]"

let rec expr_text expr =
  match expr.node with
  | Int n -> string_of_int n
  | Var name -> name
  | Add (a, b) -> "(" ^ expr_text a ^ " + " ^ expr_text b ^ ")"
  | Fun (name, body) -> "(fun " ^ name ^ " -> " ^ expr_text body ^ ")"
  | Apply (f, arg) -> "(" ^ expr_text f ^ " " ^ expr_text arg ^ ")"
  | Let (name, init, body) ->
      "(let " ^ name ^ " = " ^ expr_text init ^ " in " ^ expr_text body ^ ")"

let show label = function
  | Ok (expr, ids) ->
      Printf.printf "%s: %s\nModificati: %s\n" label (expr_text expr)
        (ids_text ids)
  | Error Selection_absent -> Printf.printf "%s: Selection_absent\n" label
  | Error (Invalid_name name) ->
      Printf.printf "%s: Invalid_name %S\n" label name
  | Error (Scope_conflict ids) ->
      Printf.printf "%s: Scope_conflict %s\n" label (ids_text ids)

let () =
  (* Il riferimento 6 nell'inizializzazione vede il parametro esterno.
     Il riferimento 7 nel corpo vede invece il let interno omonimo. *)
  let nested =
    e 1 (Fun ("x",
      e 2 (Add (
        e 3 (Var "x"),
        e 4 (Let ("x", e 6 (Var "x"), e 7 (Var "x")))))))
  in
  show "Rinomina con omonimo annidato"
    (rename nested ~binder_id:1 ~new_name:"z");
  (* Rinominare x in y catturerebbe il riferimento libero 13.
     Il riferimento 12 continua a risolvere al parametro 10. *)
  let capture =
    e 10 (Fun ("x", e 11 (Add (e 12 (Var "x"), e 13 (Var "y")))))
  in
  show "Cattura di un riferimento libero"
    (rename capture ~binder_id:10 ~new_name:"y")
