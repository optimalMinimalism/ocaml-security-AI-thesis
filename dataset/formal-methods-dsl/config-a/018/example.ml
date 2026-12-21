open Decision_table

let table = {
  variables = [{ name = "x"; domain = Integers [0; 1; 2] }];
  rows = [
    { id = "first"; condition = Equal (Variable "x", Literal (Int 0)); action = "route A" };
    { id = "second"; condition = Equal (Variable "x", Literal (Int 0)); action = "route B" };
    { id = "third"; condition = Equal (Variable "x", Literal (Int 1)); action = "route C" };
  ];
}

let string_of_value = function
  | Bool b -> string_of_bool b
  | Int i -> string_of_int i
  | Enum (domain, label) -> domain ^ "." ^ label

let show_assignment assignment =
  assignment |> List.map (fun (name, value) -> name ^ "=" ^ string_of_value value)
  |> String.concat ", "

let () =
  match check table with
  | Error errors ->
      List.iter (fun e -> Printf.eprintf "%s\n" e.message) errors;
      exit 1
  | Ok checked ->
      let report = analyze checked in
      Printf.printf "Uncovered: %d\n" report.uncovered_count;
      Option.iter (fun a -> Printf.printf "Example: %s\n" (show_assignment a)) report.uncovered_example;
      List.iter (fun o ->
        Printf.printf "Overlap %s / %s: %s (%s)\n" o.first o.second
          (match o.kind with Concordant -> "concordant" | Discordant -> "discordant")
          (show_assignment o.witness)) report.overlaps;
      List.iter (fun u ->
        Printf.printf "Unselected %s: %s\n" u.row_id
          (match u.reason with Impossible -> "impossible" | Always_preceded -> "always preceded")) report.unselected;
      match evaluate checked ["x", Int 0] with
      | Ok (Match (id, action)) -> Printf.printf "Selected: %s -> %s\n" id action
      | Ok No_match -> print_endline "No match"
      | Error errors -> List.iter (fun e -> Printf.eprintf "%s\n" e.message) errors
