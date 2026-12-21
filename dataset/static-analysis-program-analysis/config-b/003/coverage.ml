open Yojson.Basic.Util

let field name json = member name json
let strings json = json |> to_list |> List.map to_string

let combination_json values =
  `List (List.map (fun value -> `String value) values)

let combinations_json values =
  `List (List.map combination_json values)

let rec cartesian = function
  | [] -> [[]]
  | constructors :: rest ->
      let suffixes = cartesian rest in
      List.concat_map
        (fun constructor ->
          List.map (fun suffix -> constructor :: suffix) suffixes)
        constructors

let matches pattern combination =
  List.for_all2
    (fun expected actual -> expected = "_" || expected = actual)
    pattern combination

let analyze document =
  let declarations = field "enums" document |> to_list in
  let enums = Hashtbl.create (List.length declarations) in
  List.iter
    (fun declaration ->
      let name = field "name" declaration |> to_string in
      let constructors = field "constructors" declaration |> strings in
      if Hashtbl.mem enums name then
        invalid_arg ("Tipo duplicato: " ^ name);
      if constructors = [] then
        invalid_arg ("Enumerazione vuota: " ^ name);
      let seen = Hashtbl.create (List.length constructors) in
      List.iter
        (fun constructor ->
          if constructor = "_" || Hashtbl.mem seen constructor then
            invalid_arg ("Costruttore non valido: " ^ constructor);
          Hashtbl.add seen constructor ())
        constructors;
      Hashtbl.add enums name constructors)
    declarations;
  let columns = field "columns" document |> strings in
  if columns = [] then invalid_arg "Il prodotto deve avere almeno una colonna";
  let domains =
    List.map
      (fun name ->
        match Hashtbl.find_opt enums name with
        | Some constructors -> constructors
        | None -> invalid_arg ("Tipo sconosciuto: " ^ name))
      columns
  in
  let total =
    List.fold_left
      (fun size domain ->
        let count = List.length domain in
        if count > 10000 / size then
          invalid_arg "Il prodotto supera 10000 combinazioni";
        size * count)
      1 domains
  in
  let combinations = Array.of_list (cartesian domains) in
  let covered = Array.make total false in
  let clauses = field "clauses" document |> to_list in
  let results =
    List.map
      (fun clause ->
        let id = field "id" clause in
        let pattern = field "pattern" clause |> strings in
        if List.length pattern <> List.length columns then
          invalid_arg "Lunghezza del pattern non valida";
        List.iter2
          (fun element domain ->
            if element <> "_" && not (List.mem element domain) then
              invalid_arg ("Costruttore sconosciuto nella colonna: " ^ element))
          pattern domains;
        let matched_count = ref 0 in
        let new_count = ref 0 in
        let newly_covered = ref [] in
        Array.iteri
          (fun index combination ->
            if matches pattern combination then begin
              incr matched_count;
              if not covered.(index) then begin
                covered.(index) <- true;
                incr new_count;
                newly_covered := combination :: !newly_covered
              end
            end)
          combinations;
        let classification =
          if !new_count = 0 then "irraggiungibile"
          else if !new_count < !matched_count then "parzialmente sovrapposta"
          else "priva di sovrapposizioni"
        in
        `Assoc [
          "id", id;
          "matched_count", `Int !matched_count;
          "new_count", `Int !new_count;
          "classification", `String classification;
          "newly_covered", combinations_json (List.rev !newly_covered)
        ])
      clauses
  in
  let missing = ref [] in
  Array.iteri
    (fun index combination ->
      if not covered.(index) then missing := combination :: !missing)
    combinations;
  let missing = List.rev !missing in
  `Assoc [
    "total_combinations", `Int total;
    "exhaustive", `Bool (missing = []);
    "missing", combinations_json missing;
    "clauses", `List results
  ]
