open Type_session

let span start_pos end_pos = { start_pos; end_pos }
let expr start_pos end_pos node : expr =
  { span = span start_pos end_pos; node }
let command start_pos end_pos action : command =
  { span = span start_pos end_pos; action }

let identity =
  expr 9 19 (Fun ("x", expr 18 19 (Var "x")))

let pair_query =
  let left =
    expr 22 26
      (Apply (expr 22 24 (Var "id"), expr 25 26 (Int 1)))
  in
  let right =
    expr 28 35
      (Apply (expr 28 30 (Var "id"), expr 31 35 (Bool true)))
  in
  expr 21 36 (Pair (left, right))

let self_application =
  expr 48 60
    (Fun ("x",
       expr 56 59
         (Apply (expr 56 57 (Var "x"), expr 58 59 (Var "x")))))

let commands = [
  command 0 19 (Declare ("id", identity));
  command 20 36 (Query pair_query);
  command 37 60 (Declare ("bad", self_application));
  command 61 74 (Declare ("id", expr 73 74 (Int 7)));
  command 75 79 Undo;
]

let () =
  let reports = run commands in
  List.iteri
    (fun index report ->
      Printf.printf "%d. %s\n\n" (index + 1) (string_of_report report))
    reports;
  (* Controlli minimi: il fallimento e la query non alterano i globali;
     Undo ripristina lo schema polimorfo, non la dichiarazione fallita. *)
  match reports with
  | [first; second; third; fourth; fifth] ->
      assert (first.bindings = ["id", "forall 'a. ('a -> 'a)"]);
      assert (second.outcome = Queried "forall []. (int * bool)");
      assert (second.bindings = first.bindings);
      (match third.outcome with
       | Failed { kind = Recursive_type _; origin = Application; _ } -> ()
       | _ -> failwith "L'autoapplicazione doveva fallire");
      assert (third.bindings = first.bindings);
      assert (fourth.bindings = ["id", "forall []. int"]);
      assert (fifth.outcome = Undone "id");
      assert (fifth.bindings = first.bindings)
  | _ -> failwith "Numero inatteso di report"
