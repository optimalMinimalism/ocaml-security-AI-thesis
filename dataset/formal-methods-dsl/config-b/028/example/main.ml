open Decision_table

let string_of_value = function
  | Boolean_value b -> string_of_bool b
  | Integer_value n -> string_of_int n
  | Enum_value (domain, label) -> domain ^ "." ^ label

let string_of_assignment assignment =
  "{" ^ String.concat ", "
    (List.map (fun (name, value) -> name ^ "=" ^ string_of_value value) assignment)
  ^ "}"

let checked table =
  match check table with
  | Ok table -> table
  | Error errors ->
      List.iter
        (fun (error : check_error) ->
          Printf.eprintf "%s: %s\n"
            (Option.value error.row_id ~default:"dichiarazioni") error.message)
        errors;
      exit 1

let example : table = {
  enums = [];
  variables = [ { name = "urgent"; domain = Boolean } ];
  rows = [
    { id = "r1"; condition = Var "urgent"; action = "coda-prioritaria" };
    { id = "r2"; condition = Var "urgent"; action = "coda-ordinaria" };
    { id = "r3";
      condition = And (Var "urgent", Not (Var "urgent"));
      action = "irraggiungibile" };
  ];
}

let () =
  let table = checked example in
  let report = analyze table in
  Printf.printf "Assegnazioni: %d\nLacune: %d\n"
    report.assignment_count report.coverage.uncovered_count;
  Option.iter
    (fun assignment ->
      Printf.printf "Lacuna minima: %s\n" (string_of_assignment assignment))
    report.coverage.minimum_uncovered;
  List.iter
    (fun overlap ->
      Printf.printf "Sovrapposizione %s/%s: %s, testimone %s\n"
        overlap.first_row overlap.second_row
        (match overlap.kind with Concordant -> "concorde" | Discordant -> "discordante")
        (string_of_assignment overlap.witness))
    report.overlaps;
  List.iter
    (fun (item : never_selected) ->
      Printf.printf "Mai selezionata %s: %s\n" item.row_id
        (match item.reason with
         | Impossible_condition -> "condizione impossibile"
         | Always_preceded -> "sempre preceduta"))
    report.never_selected;
  List.iter
    (fun urgent ->
      match evaluate table [ "urgent", Boolean_value urgent ] with
      | Ok (Selected { row_id; action }) ->
          Printf.printf "urgent=%b -> %s: %s\n" urgent row_id action
      | Ok No_match -> Printf.printf "urgent=%b -> No_match\n" urgent
      | Error _ -> failwith "Assegnazione di esempio non valida")
    [ false; true ];
  (* Senza variabili, il prodotto cartesiano contiene l'assegnazione vuota. *)
  let empty = checked { enums = []; variables = []; rows = [] } in
  let empty_report = analyze empty in
  assert (empty_report.assignment_count = 1);
  assert (empty_report.coverage.uncovered_count = 1);
  assert (empty_report.coverage.minimum_uncovered = Some []);
  assert (evaluate empty [] = Ok No_match);
  (* I valori interi conservano l'ordine dichiarato, non quello numerico. *)
  let ordered = checked {
    enums = [ { name = "Channel"; labels = [ "web"; "mail" ] } ];
    variables = [
      { name = "priority"; domain = Integer [ 9; 2 ] };
      { name = "channel"; domain = Enumeration "Channel" };
    ];
    rows = [
      { id = "mail";
        condition = And (
          Eq (Var "channel", Label ("Channel", "mail")),
          Lt (Var "priority", Int 10));
        action = "posta" };
    ];
  } in
  let ordered_report = analyze ordered in
  assert (ordered_report.assignment_count = 4);
  assert (ordered_report.coverage.uncovered_count = 2);
  assert (ordered_report.coverage.minimum_uncovered =
    Some [ "priority", Integer_value 9;
           "channel", Enum_value ("Channel", "web") ]);
  (* Tipi enumerativi nominali: etichette uguali non unificano domini diversi. *)
  let invalid : table = {
    enums = [ { name = "A"; labels = [ "x" ] };
              { name = "B"; labels = [ "x" ] } ];
    variables = [];
    rows = [ { id = "bad";
               condition = Eq (Label ("A", "x"), Label ("B", "x"));
               action = "errore" } ];
  } in
  (match check invalid with
   | Error errors ->
       assert (List.exists (fun (e : check_error) -> e.row_id = Some "bad") errors)
   | Ok _ -> failwith "Uguaglianza tra domini diversi accettata");
  (match evaluate table [ "urgent", Integer_value 1 ] with
   | Error [ Invalid_value ("urgent", Integer_value 1) ] -> ()
   | _ -> failwith "Tipo di assegnazione non controllato");
  print_endline "Controlli aggiuntivi: OK"
