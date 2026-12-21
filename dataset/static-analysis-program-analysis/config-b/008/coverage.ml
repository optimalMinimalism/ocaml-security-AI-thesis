open Yojson.Basic.Util

let combinations domains =
  let rec product = function
    | [] -> [[]]
    | constructors :: rest ->
        let tails = product rest in
        List.concat_map
          (fun constructor -> List.map (fun tail -> constructor :: tail) tails)
          constructors
  in
  product domains

let matches pattern combination =
  List.for_all2
    (fun expected actual -> expected = "_" || expected = actual)
    pattern combination

let json_combination combination =
  `List (List.map (fun constructor -> `String constructor) combination)

let analyze document =
  let enums =
    document |> member "enums" |> to_list
    |> List.map (fun declaration ->
           let name = declaration |> member "name" |> to_string in
           let constructors =
             declaration |> member "constructors" |> to_list
             |> List.map to_string
           in
           (name, constructors))
  in
  let domains =
    document |> member "columns" |> to_list |> List.map to_string
    |> List.map (fun name -> List.assoc name enums)
  in
  let values = Array.of_list (combinations domains) in
  let covered = Array.make (Array.length values) false in
  let analyze_clause clause =
    let id = member "id" clause in
    let pattern = clause |> member "pattern" |> to_list |> List.map to_string in
    let matched_count = ref 0 in
    let newly_covered = ref [] in
    Array.iteri
      (fun index combination ->
        if matches pattern combination then begin
          incr matched_count;
          if not covered.(index) then begin
            covered.(index) <- true;
            newly_covered := combination :: !newly_covered
          end
        end)
      values;
    let newly_covered = List.rev !newly_covered in
    let new_count = List.length newly_covered in
    let classification =
      if new_count = 0 then "irraggiungibile"
      else if new_count < !matched_count then "parzialmente sovrapposta"
      else "priva di sovrapposizioni"
    in
    `Assoc
      [ ("id", id);
        ("matched_count", `Int !matched_count);
        ("new_count", `Int new_count);
        ("classification", `String classification);
        ("newly_covered", `List (List.map json_combination newly_covered)) ]
  in
  let clauses =
    document |> member "clauses" |> to_list |> List.map analyze_clause
  in
  let missing = ref [] in
  Array.iteri
    (fun index combination ->
      if not covered.(index) then missing := combination :: !missing)
    values;
  let missing = List.rev !missing in
  `Assoc
    [ ("total_combinations", `Int (Array.length values));
      ("exhaustive", `Bool (missing = []));
      ("missing", `List (List.map json_combination missing));
      ("clauses", `List clauses) ]
