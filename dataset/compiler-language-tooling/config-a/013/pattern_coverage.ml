type enum_decl = { name : string; constructors : string list }
type pattern = Any | Constructor of string
type clause = { patterns : pattern list; equalities : (int * int) list }
type clause_report = { index : int; newly_covered : string list list; unreachable : bool }
type report = { clauses : clause_report list; missing : string list list; exhaustive : bool }
type error = string

let analyze declarations positions clauses =
  let ( let* ) = Result.bind in
  let types = Hashtbl.create 16 in
  let rec validate_declarations = function
    | [] -> Ok ()
    | decl :: rest ->
        if Hashtbl.mem types decl.name then
          Error (Printf.sprintf "Duplicate type name: %s" decl.name)
        else if decl.constructors = [] then
          Error (Printf.sprintf "Type %s has no constructors" decl.name)
        else
          let seen = Hashtbl.create 16 in
          let rec check = function
            | [] -> Ok ()
            | constructor :: tail ->
                if Hashtbl.mem seen constructor then
                  Error (Printf.sprintf "Duplicate constructor %s in type %s" constructor decl.name)
                else (Hashtbl.add seen constructor (); check tail)
          in
          let* () = check decl.constructors in
          Hashtbl.add types decl.name decl.constructors;
          validate_declarations rest
  in
  let* () = validate_declarations declarations in
  let* () = if positions = [] then Error "The tuple must have at least one position" else Ok () in
  let position_types = Array.of_list positions in
  let arity = Array.length position_types in
  let rec resolve = function
    | [] -> Ok []
    | name :: rest ->
        (match Hashtbl.find_opt types name with
         | None -> Error (Printf.sprintf "Unknown type: %s" name)
         | Some constructors ->
             let* tail = resolve rest in
             Ok (constructors :: tail))
  in
  let* domains = resolve positions in
  let validate_clause index clause =
    if List.length clause.patterns <> arity then
      Error (Printf.sprintf "Clause %d has arity %d; expected %d" index (List.length clause.patterns) arity)
    else
      let rec check_patterns position = function
        | [] -> Ok ()
        | pattern :: rest ->
            let type_name = position_types.(position) in
            let allowed = Hashtbl.find types type_name in
            (match pattern with
             | Constructor c when not (List.mem c allowed) ->
                 Error (Printf.sprintf "Clause %d: constructor %s does not belong to type %s at position %d" index c type_name position)
             | _ -> check_patterns (position + 1) rest)
      in
      let rec check_equalities = function
        | [] -> Ok ()
        | (a, b) :: rest ->
            if a < 0 || a >= arity || b < 0 || b >= arity then
              Error (Printf.sprintf "Clause %d: equality indices (%d, %d) are out of range" index a b)
            else if position_types.(a) <> position_types.(b) then
              Error (Printf.sprintf "Clause %d: equality indices (%d, %d) have different types" index a b)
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
    | [] -> [ [] ]
    | domain :: rest ->
        let tails = product rest in
        List.concat_map (fun value -> List.map (fun tail -> value :: tail) tails) domain
  in
  let tuples = product domains in
  let matches clause tuple =
    let values = Array.of_list tuple in
    List.for_all2 (fun pattern value -> match pattern with Any -> true | Constructor c -> c = value) clause.patterns tuple
    && List.for_all (fun (a, b) -> values.(a) = values.(b)) clause.equalities
  in
  let rec process index remaining reports = function
    | [] ->
        { clauses = List.rev reports; missing = remaining; exhaustive = remaining = [] }
    | clause :: rest ->
        let newly_covered, remaining = List.partition (matches clause) remaining in
        let entry = { index; newly_covered; unreachable = newly_covered = [] } in
        process (index + 1) remaining (entry :: reports) rest
  in
  Ok (process 0 tuples [] clauses)
