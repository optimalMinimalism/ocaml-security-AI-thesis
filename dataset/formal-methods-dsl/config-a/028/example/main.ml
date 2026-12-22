open Decision_table

let string_of_value = function
  | Bool_value b -> string_of_bool b
  | Int_value n -> string_of_int n
  | Enum_value (domain, label) -> domain ^ "." ^ label

let show_assignment assignment =
  "{" ^ String.concat ", "
    (List.map (fun (name, value) -> name ^ "=" ^ string_of_value value) assignment)
  ^ "}"

let table = {
  variables = [
    { name = "p"; domain = Boolean [false; true] };
    { name = "q"; domain = Boolean [false; true] };
  ];
  rows = [
    { id = "r1"; condition = Variable "p"; action = "route_A" };
    { id = "r2"; condition = Variable "p"; action = "route_B" };
    { id = "r3"; condition = Variable "q"; action = "route_C" };
  ];
}

let () =
  match check table with
  | Error errors ->
      List.iter (fun (e : error) ->
        Printf.eprintf "%s: %s\n"
          (Option.value e.row_id ~default:"dichiarazione") e.message) errors;
      exit 1
  | Ok checked ->
      let report = analyze checked in
      Printf.printf "Assegnazioni: %d; scoperte: %d\n"
        report.assignment_count report.uncovered_count;
      Option.iter (fun a -> Printf.printf "Lacuna minima: %s\n" (show_assignment a))
        report.uncovered_example;
      List.iter (fun o ->
        Printf.printf "Sovrapposizione %s/%s: %s, testimone %s\n"
          o.first_row o.second_row
          (match o.kind with Concordant -> "concorde" | Discordant -> "discordante")
          (show_assignment o.witness)) report.overlaps;
      List.iter (fun (u : unselected) ->
        Printf.printf "%s mai selezionata: %s\n" u.row_id
          (match u.reason with
           | Impossible_condition -> "condizione impossibile"
           | Always_preceded -> "sempre preceduta")) report.never_selected;
      match evaluate checked ["p", Bool_value true; "q", Bool_value false] with
      | Ok (Selected { row_id; action }) ->
          Printf.printf "Valutazione: %s -> %s\n" row_id action
      | Ok No_match -> print_endline "No_match"
      | Error _ -> failwith "Assegnazione di esempio non valida"
