open Decision_table

let table = {
  variables = [{ name = "x"; domain = Integers [0; 1; 2] }];
  rows = [
    { id = "first"; condition = Equal (Variable "x", Literal (Int 0)); action = "route-a" };
    { id = "shadowed"; condition = Equal (Variable "x", Literal (Int 0)); action = "route-b" };
    { id = "last"; condition = Equal (Variable "x", Literal (Int 1)); action = "route-c" };
  ];
}

let print_value = function
  | Bool b -> string_of_bool b
  | Int i -> string_of_int i
  | Enum (domain, label) -> domain ^ "." ^ label

let print_assignment assignment =
  String.concat ", " (List.map (fun (name, value) -> name ^ "=" ^ print_value value) assignment)

let print_errors errors =
  List.iter
    (fun (error : error) ->
      Printf.eprintf "%s%s\n"
        (match error.row_id with None -> "" | Some id -> "row " ^ id ^ ": ")
        error.message)
    errors

let () =
  match check table with
  | Error errors -> print_errors errors; exit 1
  | Ok checked ->
      let report = analyze checked in
      Printf.printf "Uncovered: %d\n" report.uncovered_count;
      (match report.uncovered_example with
       | None -> ()
       | Some example -> Printf.printf "First uncovered: %s\n" (print_assignment example));
      List.iter
        (fun (overlap : overlap) ->
          Printf.printf "Overlap %s / %s: %s at %s\n"
            overlap.first_row overlap.second_row
            (match overlap.kind with Concordant -> "concordant" | Discordant -> "discordant")
            (print_assignment overlap.witness))
        report.overlaps;
      List.iter
        (fun (row : never_selected) ->
          Printf.printf "Never selected %s: %s\n" row.row_id
            (match row.reason with Impossible_condition -> "impossible" | Always_preceded -> "always preceded"))
        report.never_selected;
      match evaluate checked ["x", Int 0] with
      | Error errors -> print_errors errors; exit 1
      | Ok No_match -> print_endline "Evaluation: no match"
      | Ok (Match { row_id; action }) -> Printf.printf "Evaluation: %s -> %s\n" row_id action
