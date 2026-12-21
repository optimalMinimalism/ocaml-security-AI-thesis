open Yojson.Basic.Util

let analyze input =
  let declarations = input |> member "enums" |> to_list in
  let enums = Hashtbl.create (List.length declarations) in
  List.iter
    (fun declaration ->
      let name = declaration |> member "name" |> to_string in
      let constructors =
        declaration |> member "constructors" |> to_list |> List.map to_string
      in
      Hashtbl.add enums name constructors)
    declarations;
  let columns = input |> member "columns" |> to_list |> List.map to_string in
  let rec product = function
    | [] -> [ [] ]
    | name :: rest ->
        let tails = product rest in
        Hashtbl.find enums name
        |> List.concat_map (fun constructor ->
               List.map (fun tail -> constructor :: tail) tails)
  in
  let combinations = Array.of_list (product columns) in
  let covered = Array.make (Array.length combinations) false in
  let json_combination combination =
    `List (List.map (fun constructor -> `String constructor) combination)
  in
  let clause_results =
    input |> member "clauses" |> to_list
    |> List.map (fun clause ->
           let id = member "id" clause in
           let pattern = clause |> member "pattern" |> to_list |> List.map to_string in
           let matched_count = ref 0 in
           let newly_covered = ref [] in
           Array.iteri
             (fun index combination ->
               if List.for_all2
                    (fun p constructor -> p = "_" || p = constructor)
                    pattern combination
               then (
                 incr matched_count;
                 if not covered.(index) then (
                   covered.(index) <- true;
                   newly_covered := combination :: !newly_covered)))
             combinations;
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
               ("newly_covered", `List (List.map json_combination newly_covered)) ])
  in
  let missing = ref [] in
  Array.iteri
    (fun index combination ->
      if not covered.(index) then missing := combination :: !missing)
    combinations;
  let missing = List.rev !missing in
  `Assoc
    [ ("total_combinations", `Int (Array.length combinations));
      ("exhaustive", `Bool (missing = []));
      ("missing", `List (List.map json_combination missing));
      ("clauses", `List clause_results) ]
