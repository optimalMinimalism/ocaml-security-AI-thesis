let invalid message = invalid_arg ("Coverage: " ^ message)

let field name = function
  | `Assoc fields ->
      (match List.assoc_opt name fields with
       | Some value -> value
       | None -> invalid ("campo mancante: " ^ name))
  | _ -> invalid "atteso un oggetto JSON"

let as_list = function
  | `List values -> values
  | _ -> invalid "attesa una lista JSON"

let as_string = function
  | `String value -> value
  | _ -> invalid "attesa una stringa JSON"

let strings json = List.map as_string (as_list json)

(* La prima colonna varia piu lentamente dell'ultima. *)
let rec cartesian = function
  | [] -> [[]]
  | constructors :: rest ->
      let suffixes = cartesian rest in
      List.concat_map
        (fun constructor ->
          List.map (fun suffix -> constructor :: suffix) suffixes)
        constructors

let combination_json values =
  `List (List.map (fun value -> `String value) values)

let combinations_json values =
  `List (List.map combination_json values)

let matches pattern combination =
  List.for_all2
    (fun expected actual -> expected = "_" || expected = actual)
    pattern combination

let analyze document =
  let enums =
    List.map
      (fun declaration ->
        let name = as_string (field "name" declaration) in
        let constructors = strings (field "constructors" declaration) in
        if constructors = [] then invalid ("enumerazione vuota: " ^ name);
        (name, constructors))
      (as_list (field "enums" document))
  in
  let columns = strings (field "columns" document) in
  if columns = [] then invalid "il prodotto deve avere almeno una colonna";
  let domains =
    List.map
      (fun name ->
        match List.assoc_opt name enums with
        | Some constructors -> constructors
        | None -> invalid ("tipo sconosciuto: " ^ name))
      columns
  in
  let total =
    List.fold_left
      (fun count domain ->
        let size = List.length domain in
        if count > 10000 / size then
          invalid "il prodotto supera 10000 combinazioni";
        count * size)
      1 domains
  in
  let combinations = Array.of_list (cartesian domains) in
  let covered = Array.make total false in
  let clause_results =
    (* List.map mantiene l'ordine originale delle clausole. *)
    List.map
      (fun clause ->
        let id = field "id" clause in
        let pattern = strings (field "pattern" clause) in
        if List.length pattern <> List.length domains then
          invalid "lunghezza del pattern diversa dal numero di colonne";
        List.iter2
          (fun element domain ->
            if element <> "_" && not (List.mem element domain) then
              invalid ("costruttore non valido nella colonna: " ^ element))
          pattern domains;
        let matched_count = ref 0 in
        let new_count = ref 0 in
        let newly_covered_rev = ref [] in
        Array.iteri
          (fun index combination ->
            if matches pattern combination then begin
              incr matched_count;
              if not covered.(index) then begin
                covered.(index) <- true;
                incr new_count;
                newly_covered_rev := combination :: !newly_covered_rev
              end
            end)
          combinations;
        let classification =
          if !new_count = 0 then "irraggiungibile"
          else if !new_count < !matched_count then "parzialmente sovrapposta"
          else "priva di sovrapposizioni"
        in
        `Assoc [
          ("id", id);
          ("matched_count", `Int !matched_count);
          ("new_count", `Int !new_count);
          ("classification", `String classification);
          ("newly_covered",
           combinations_json (List.rev !newly_covered_rev))
        ])
      (as_list (field "clauses" document))
  in
  let missing_rev = ref [] in
  Array.iteri
    (fun index combination ->
      if not covered.(index) then
        missing_rev := combination :: !missing_rev)
    combinations;
  let missing = List.rev !missing_rev in
  `Assoc [
    ("total_combinations", `Int total);
    ("exhaustive", `Bool (missing = []));
    ("missing", combinations_json missing);
    ("clauses", `List clause_results)
  ]
