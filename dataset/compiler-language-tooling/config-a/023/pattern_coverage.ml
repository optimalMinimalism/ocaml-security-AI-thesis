type enum_decl = {
  name : string;
  constructors : string list;
}

type pattern = Any | Constructor of string

type clause = {
  patterns : pattern list;
  equalities : (int * int) list;
}

type tuple = string list

type clause_report = {
  index : int;
  newly_covered : tuple list;
  unreachable : bool;
}

type report = {
  clauses : clause_report list;
  missing : tuple list;
  exhaustive : bool;
}

type error =
  | Duplicate_type of string
  | Empty_constructors of string
  | Duplicate_constructor of { type_name : string; constructor : string }
  | Empty_tuple
  | Unknown_type of { position : int; type_name : string }
  | Wrong_arity of { clause_index : int; expected : int; actual : int }
  | Unknown_constructor of {
      clause_index : int;
      position : int;
      type_name : string;
      constructor : string;
    }
  | Invalid_index of { clause_index : int; index : int; arity : int }
  | Incompatible_equality of {
      clause_index : int;
      left : int;
      right : int;
      left_type : string;
      right_type : string;
    }

(* Eccezione privata, intercettata esclusivamente al confine di analyze. *)
exception Invalid_input of error

let reject error = raise (Invalid_input error)

let validate_declarations (declarations : enum_decl list) =
  let types = Hashtbl.create 16 in
  List.iter
    (fun (declaration : enum_decl) ->
      if Hashtbl.mem types declaration.name then
        reject (Duplicate_type declaration.name);
      if declaration.constructors = [] then
        reject (Empty_constructors declaration.name);
      let seen = Hashtbl.create 16 in
      List.iter
        (fun constructor ->
          if Hashtbl.mem seen constructor then
            reject
              (Duplicate_constructor
                 { type_name = declaration.name; constructor });
          Hashtbl.add seen constructor ())
        declaration.constructors;
      Hashtbl.add types declaration.name declaration)
    declarations;
  types

let resolve_positions types tuple_types =
  if tuple_types = [] then reject Empty_tuple;
  tuple_types
  |> List.mapi (fun position type_name ->
         match Hashtbl.find_opt types type_name with
         | Some declaration -> declaration
         | None -> reject (Unknown_type { position; type_name }))
  |> Array.of_list

let validate_clause positions clause_index (clause : clause) =
  let arity = Array.length positions in
  let actual = List.length clause.patterns in
  if actual <> arity then
    reject (Wrong_arity { clause_index; expected = arity; actual });
  List.iteri
    (fun position pattern ->
      match pattern with
      | Any -> ()
      | Constructor constructor ->
          let declaration = positions.(position) in
          if not (List.mem constructor declaration.constructors) then
            reject
              (Unknown_constructor
                 {
                   clause_index;
                   position;
                   type_name = declaration.name;
                   constructor;
                 }))
    clause.patterns;
  let validate_index index =
    if index < 0 || index >= arity then
      reject (Invalid_index { clause_index; index; arity })
  in
  List.iter
    (fun (left, right) ->
      validate_index left;
      validate_index right;
      let left_type = positions.(left).name in
      let right_type = positions.(right).name in
      if left_type <> right_type then
        reject
          (Incompatible_equality
             { clause_index; left; right; left_type; right_type }))
    clause.equalities

let rec cartesian_product = function
  | [] -> [ [] ]
  | constructors :: rest ->
      let suffixes = cartesian_product rest in
      List.concat_map
        (fun constructor ->
          List.map (fun suffix -> constructor :: suffix) suffixes)
        constructors

let matches (clause : clause) tuple =
  let patterns_match =
    List.for_all2
      (fun pattern value ->
        match pattern with
        | Any -> true
        | Constructor constructor -> constructor = value)
      clause.patterns tuple
  in
  patterns_match
  &&
  let values = Array.of_list tuple in
  List.for_all
    (fun (left, right) -> values.(left) = values.(right))
    clause.equalities

let analyze ~declarations ~tuple_types ~(clauses : clause list) =
  try
    let types = validate_declarations declarations in
    let positions = resolve_positions types tuple_types in
    List.iteri (validate_clause positions) clauses;
    let universe =
      Array.to_list positions
      |> List.map (fun declaration -> declaration.constructors)
      |> cartesian_product
    in
    let rec process index remaining reports = function
      | [] ->
          {
            clauses = List.rev reports;
            missing = remaining;
            exhaustive = remaining = [];
          }
      | clause :: rest ->
          (* partition conserva l'ordine relativo in entrambe le liste. *)
          let newly_covered, remaining =
            List.partition (matches clause) remaining
          in
          let clause_report =
            { index; newly_covered; unreachable = newly_covered = [] }
          in
          process (index + 1) remaining (clause_report :: reports) rest
    in
    Ok (process 0 universe [] clauses)
  with Invalid_input error -> Error error

let string_of_error = function
  | Duplicate_type name ->
      Printf.sprintf "Tipo enumerativo duplicato: %S." name
  | Empty_constructors name ->
      Printf.sprintf "Il tipo %S deve dichiarare almeno un costruttore." name
  | Duplicate_constructor { type_name; constructor } ->
      Printf.sprintf "Costruttore %S duplicato nel tipo %S."
        constructor type_name
  | Empty_tuple ->
      "La tupla deve avere almeno una posizione."
  | Unknown_type { position; type_name } ->
      Printf.sprintf "Tipo sconosciuto %S alla posizione %d."
        type_name position
  | Wrong_arity { clause_index; expected; actual } ->
      Printf.sprintf
        "Clausola %d: arita' errata, attesa %d, ricevuta %d."
        clause_index expected actual
  | Unknown_constructor { clause_index; position; type_name; constructor } ->
      Printf.sprintf
        "Clausola %d, posizione %d: il costruttore %S non appartiene al tipo %S."
        clause_index position constructor type_name
  | Invalid_index { clause_index; index; arity } ->
      Printf.sprintf
        "Clausola %d: indice %d inesistente; gli indici validi vanno da 0 a %d."
        clause_index index (arity - 1)
  | Incompatible_equality
      { clause_index; left; right; left_type; right_type } ->
      Printf.sprintf
        "Clausola %d: uguaglianza tra posizioni %d (%S) e %d (%S) di tipi diversi."
        clause_index left left_type right right_type
