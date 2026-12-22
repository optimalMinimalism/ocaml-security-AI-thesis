open Configurator

let get = function Ok x -> x | Error _ -> failwith "Risultato inatteso"
let session text = get (Session.create text)
let updated = function Session.Updated _ -> () | _ -> assert false
let classification s name = List.assoc name (Session.inspect s).classifications

let () =
  let text = {|feature a; feature b; feature c;
constraint i: a -> b;
constraint x: !(b && c);
default c = true;|} in
  let s = session text in
  assert ((Session.inspect s).proposal = ["a", false; "b", false; "c", true]);
  updated (Session.apply s (Session.Choose ("a", true)));
  let chosen = Session.inspect s in
  (match classification s "b" with
   | Session.Fixed (true, Session.Derived _) -> ()
   | _ -> assert false);
  (match classification s "c" with
   | Session.Fixed (false, Session.Derived _) -> ()
   | _ -> assert false);
  let solver = get (Solver.create (get (Parser.parse text))) in
  let check_minimal items opposite =
    let extra = match opposite with
      | None -> []
      | Some (name, value) ->
          [Solver.Choice { id = -1; name; value }]
    in
    assert (Solver.models solver (items @ extra) = []);
    List.iteri (fun i _ ->
      let smaller = List.filteri (fun j _ -> i <> j) items in
      assert (Solver.models solver (smaller @ extra) <> [])) items
  in
  List.iter (fun (name, c) -> match c with
    | Session.Fixed (b, Session.Derived items) -> check_minimal items (Some (name, not b))
    | _ -> ()) chosen.classifications;
  (match Session.apply s (Session.Choose ("c", true)) with
   | Session.Rejected (Session.Incompatible { candidate; core }) ->
       assert (candidate.id = 2);
       assert (List.exists (function
         | Solver.Choice c -> c.id = candidate.id
         | _ -> false) core);
       check_minimal core None
   | _ -> assert false);
  assert (Session.inspect s = chosen);
  (match Session.apply s (Session.Choose ("a", true)) with
   | Session.Unchanged _ -> () | _ -> assert false);
  updated (Session.apply s (Session.Remove "a"));
  (match Session.apply s Session.Undo with
   | Session.Undone v -> assert (v = chosen) | _ -> assert false);
  (match Session.apply s Session.Export with
   | Session.Exported values -> assert (List.length values = 3)
   | _ -> assert false);
  (match Session.apply s Session.Undo with
   | Session.Undone v -> assert (v.choices = []) | _ -> assert false);
  (match Session.apply s Session.Undo with
   | Session.Rejected Session.Empty_history -> () | _ -> assert false);
  (match Session.apply s (Session.Remove "a") with
   | Session.Rejected (Session.No_explicit_choice "a") -> () | _ -> assert false);
  (match Session.apply s Session.Export with
   | Session.Rejected (Session.Unresolved ["a"; "b"; "c"]) -> ()
   | _ -> assert false);
  let replacement = session "feature a; feature b;" in
  updated (Session.apply replacement (Session.Choose ("a", true)));
  updated (Session.apply replacement (Session.Choose ("b", false)));
  updated (Session.apply replacement (Session.Choose ("a", false)));
  assert (List.map (fun (c : Solver.choice) -> c.name)
    (Session.inspect replacement).choices = ["b"; "a"]);
  (match Session.apply replacement Session.Undo with
   | Session.Undone v ->
       assert (List.map (fun (c : Solver.choice) -> c.name) v.choices = ["a"; "b"])
   | _ -> assert false);
  (match Session.create "feature a; constraint p: a; constraint n: !a;" with
   | Error (Session.Inconsistent core) -> assert (List.length core = 2)
   | _ -> assert false);
  (match Session.create "feature a; constraint p: missing;" with
   | Error (Session.Diagnostics [{ name = Some "missing"; _ }]) -> ()
   | _ -> assert false);
  (match Parser.parse "feature a;\nconstraint p: @;" with
   | Error [{ position = Some { line = 2; column = 15 }; _ }] -> ()
   | _ -> assert false);
  let parsed = get (Parser.parse
    "feature a; feature b; feature c; constraint p: a -> b -> c;") in
  (match parsed.constraints with
   | [{ Syntax.expression = Syntax.Implies (_, Syntax.Implies (_, _)); _ }] -> ()
   | _ -> assert false);
  let empty = session "" in
  (match Session.apply empty Session.Export with
   | Session.Exported [] -> () | _ -> assert false);
  print_endline "Test superati"
