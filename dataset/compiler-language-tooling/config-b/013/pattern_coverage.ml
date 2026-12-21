type enum_decl = { name : string; constructors : string list }
type pattern = Any | Constructor of string
type clause = { patterns : pattern list; equalities : (int * int) list }
type clause_report = { index : int; first_covered : string list list; unreachable : bool }
type report = { clauses : clause_report list; missing : string list list; exhaustive : bool }
type error = string

let ( let* ) result f = match result with Ok value -> f value | Error _ as error -> error

let analyze declarations tuple_types clauses =
  let types = Hashtbl.create (List.length declarations) in
  let rec validate_declarations = function
    | [] -> Ok ()
    | decl :: rest ->
        if Hashtbl.mem types decl.name then
          Error (Printf.sprintf "Tipo duplicato: %s" decl.name)
        else if decl.constructors = [] then
          Error (Printf.sprintf "Il tipo %s non ha costruttori" decl.name)
        else
          let seen = Hashtbl.create (List.length decl.constructors) in
          let rec check_constructors = function
            | [] -> Ok ()
            | constructor :: tail ->
                if Hashtbl.mem seen constructor then
                  Error (Printf.sprintf "Costruttore duplicato %s nel tipo %s" constructor decl.name)
                else (Hashtbl.add seen constructor (); check_constructors tail)
          in
          let* () = check_constructors decl.constructors in
          Hashtbl.add types decl.name decl.constructors;
          validate_declarations rest
  in
  let* () = validate_declarations declarations in
  let* () = if tuple_types = [] then Error "La tupla deve avere almeno una posizione" else Ok () in
  let rec resolve = function
    | [] -> Ok []
    | name :: rest ->
        (match Hashtbl.find_opt types name with
         | None -> Error (Printf.sprintf "Tipo sconosciuto: %s" name)
         | Some constructors ->
             let* tail = resolve rest in
             Ok (constructors :: tail))
  in
  let* domains = resolve tuple_types in
  let type_array = Array.of_list tuple_types in
  let domain_array = Array.of_list domains in
  let arity = Array.length type_array in
  let validate_clause index clause =
    if List.length clause.patterns <> arity then
      Error (Printf.sprintf "Clausola %d: arità errata (attesa %d, ricevuta %d)" index arity (List.length clause.patterns))
    else
      let rec check_patterns position = function
        | [] -> Ok ()
        | Any :: rest -> check_patterns (position + 1) rest
        | Constructor constructor :: rest ->
            if List.mem constructor domain_array.(position) then check_patterns (position + 1) rest
            else Error (Printf.sprintf "Clausola %d: costruttore %s non appartenente al tipo %s in posizione %d" index constructor type_array.(position) position)
      in
      let rec check_equalities = function
        | [] -> Ok ()
        | (left, right) :: rest ->
            if left < 0 || left >= arity || right < 0 || right >= arity then
              Error (Printf.sprintf "Clausola %d: indici di uguaglianza inesistenti (%d, %d)" index left right)
            else if type_array.(left) <> type_array.(right) then
              Error (Printf.sprintf "Clausola %d: uguaglianza tra tipi diversi alle posizioni %d e %d" index left right)
            else check_equalities rest
      in
      let* () = check_patterns 0 clause.patterns in
      check_equalities clause.equalities
  in
  let rec validate_clauses index = function
    | [] -> Ok ()
    | clause :: rest ->
        let* () = validate_clause index clause in
        validate_clauses (index + 1) rest
  in
  let* () = validate_clauses 0 clauses in
  let rec product = function
    | [] -> [[]]
    | domain :: rest ->
        let suffixes = product rest in
        List.concat_map (fun value -> List.map (fun suffix -> value :: suffix) suffixes) domain
  in
  let tuples = product domains in
  let matches clause tuple =
    let values = Array.of_list tuple in
    List.for_all2 (fun pattern value -> match pattern with Any -> true | Constructor expected -> expected = value) clause.patterns tuple
    && List.for_all (fun (left, right) -> values.(left) = values.(right)) clause.equalities
  in
  let rec process index remaining reports = function
    | [] ->
        { clauses = List.rev reports; missing = remaining; exhaustive = (remaining = []) }
    | clause :: rest ->
        let first_covered, remaining = List.partition (matches clause) remaining in
        let entry = { index; first_covered; unreachable = (first_covered = []) } in
        process (index + 1) remaining (entry :: reports) rest
  in
  Ok (process 0 tuples [] clauses)
