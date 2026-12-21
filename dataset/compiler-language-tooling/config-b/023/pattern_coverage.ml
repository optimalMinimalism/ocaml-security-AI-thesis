type enum_declaration = {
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
  clause_index : int;
  newly_covered : tuple list;
  unreachable : bool;
}

type report = {
  clause_reports : clause_report list;
  missing : tuple list;
  exhaustive : bool;
}

type error = { message : string }

let error_to_string error = error.message
let fail format = Printf.ksprintf (fun message -> Error { message }) format
let ( let* ) result f =
  match result with
  | Ok value -> f value
  | Error error -> Error error

let validate_declarations declarations =
  let table = Hashtbl.create 16 in
  let rec check_constructors type_name seen = function
    | [] -> Ok ()
    | constructor :: rest ->
        if Hashtbl.mem seen constructor then
          fail "Tipo %S: costruttore duplicato %S." type_name constructor
        else begin
          Hashtbl.add seen constructor ();
          check_constructors type_name seen rest
        end
  in
  let rec loop = function
    | [] -> Ok table
    | declaration :: rest ->
        if Hashtbl.mem table declaration.name then
          fail "Dichiarazione duplicata del tipo %S." declaration.name
        else if declaration.constructors = [] then
          fail "Tipo %S: la lista dei costruttori deve essere non vuota."
            declaration.name
        else
          let* () =
            check_constructors declaration.name (Hashtbl.create 16)
              declaration.constructors
          in
          Hashtbl.add table declaration.name declaration.constructors;
          loop rest
  in
  loop declarations

let resolve_domains table tuple_types =
  let rec loop position reversed = function
    | [] -> Ok (List.rev reversed)
    | name :: rest ->
        match Hashtbl.find_opt table name with
        | None ->
            fail "Posizione %d: tipo sconosciuto %S." position name
        | Some constructors ->
            loop (position + 1) (constructors :: reversed) rest
  in
  match tuple_types with
  | [] -> fail "La lista dei tipi della tupla deve essere non vuota."
  | _ -> loop 0 [] tuple_types

let validate_clauses tuple_types domains clauses =
  let types = Array.of_list tuple_types in
  let domains = Array.of_list domains in
  let arity = Array.length types in
  let rec check_patterns clause_index position = function
    | [] -> Ok ()
    | pattern :: rest ->
        let* () =
          match pattern with
          | Any -> Ok ()
          | Constructor constructor ->
              if List.mem constructor domains.(position) then Ok ()
              else
                fail
                  "Clausola %d, posizione %d: il costruttore %S non appartiene al tipo %S."
                  clause_index position constructor types.(position)
        in
        check_patterns clause_index (position + 1) rest
  in
  let check_index clause_index index =
    if index < 0 || index >= arity then
      fail
        "Clausola %d: indice %d inesistente; gli indici validi vanno da 0 a %d."
        clause_index index (arity - 1)
    else Ok ()
  in
  let rec check_equalities clause_index = function
    | [] -> Ok ()
    | (left, right) :: rest ->
        let* () = check_index clause_index left in
        let* () = check_index clause_index right in
        if types.(left) <> types.(right) then
          fail
            "Clausola %d: uguaglianza tra posizioni %d (%S) e %d (%S) di tipi diversi."
            clause_index left types.(left) right types.(right)
        else check_equalities clause_index rest
  in
  let rec loop clause_index = function
    | [] -> Ok ()
    | clause :: rest ->
        let actual = List.length clause.patterns in
        if actual <> arity then
          fail "Clausola %d: arità errata, attesa %d ma ricevuta %d."
            clause_index arity actual
        else
          let* () = check_patterns clause_index 0 clause.patterns in
          let* () = check_equalities clause_index clause.equalities in
          loop (clause_index + 1) rest
  in
  loop 0 clauses

let rec cartesian_product = function
  | [] -> [[]]
  | constructors :: rest ->
      let suffixes = cartesian_product rest in
      List.concat_map
        (fun constructor ->
          List.map (fun suffix -> constructor :: suffix) suffixes)
        constructors

(* Chiamata soltanto dopo la validazione di arità e indici. *)
let matches clause tuple =
  let values = Array.of_list tuple in
  List.for_all2
    (fun pattern value ->
      match pattern with
      | Any -> true
      | Constructor constructor -> constructor = value)
    clause.patterns tuple
  && List.for_all
       (fun (left, right) -> values.(left) = values.(right))
       clause.equalities

let analyze ~declarations ~tuple_types ~clauses =
  let* table = validate_declarations declarations in
  let* domains = resolve_domains table tuple_types in
  let* () = validate_clauses tuple_types domains clauses in
  let universe = cartesian_product domains in
  let rec cover clause_index reversed_reports remaining = function
    | [] ->
        {
          clause_reports = List.rev reversed_reports;
          missing = remaining;
          exhaustive = (remaining = []);
        }
    | clause :: rest ->
        let newly_covered, remaining =
          List.partition (matches clause) remaining
        in
        let clause_report = {
          clause_index;
          newly_covered;
          unreachable = (newly_covered = []);
        } in
        cover (clause_index + 1) (clause_report :: reversed_reports)
          remaining rest
  in
  Ok (cover 0 [] universe clauses)
