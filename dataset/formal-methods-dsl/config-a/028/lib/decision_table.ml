type domain =
  | Boolean of bool list
  | Integer of int list
  | Enumeration of string * string list

type variable = { name : string; domain : domain }
type value =
  | Bool_value of bool
  | Int_value of int
  | Enum_value of string * string

type expr =
  | Literal of value
  | Variable of string
  | Equal of expr * expr
  | Less of expr * expr
  | And of expr * expr
  | Or of expr * expr
  | Not of expr

type row = { id : string; condition : expr; action : string }
type table = { variables : variable list; rows : row list }
type assignment = (string * value) list
type error = { row_id : string option; message : string }

type typ = T_bool | T_int | T_enum of string
type typed_expr = { typ : typ; node : typed_node }
and typed_node =
  | Constant of value
  | Reference of string
  | Eq of typed_expr * typed_expr
  | Lt of typed_expr * typed_expr
  | Conjunction of typed_expr * typed_expr
  | Disjunction of typed_expr * typed_expr
  | Negation of typed_expr

type checked_row = { rid : string; predicate : typed_expr; result : string }
type checked = { declarations : variable list; rules : checked_row array }

let values = function
  | Boolean xs -> List.map (fun x -> Bool_value x) xs
  | Integer xs -> List.map (fun x -> Int_value x) xs
  | Enumeration (name, xs) -> List.map (fun x -> Enum_value (name, x)) xs

let domain_type = function
  | Boolean _ -> T_bool
  | Integer _ -> T_int
  | Enumeration (name, _) -> T_enum name

let has_duplicates xs =
  let rec loop seen = function
    | [] -> false
    | x :: rest -> List.mem x seen || loop (x :: seen) rest
  in
  loop [] xs

exception Invalid_expression of string

let check (table : table) =
  let errors = ref [] in
  let add row_id message = errors := { row_id; message } :: !errors in
  let seen_names = ref [] in
  let enums = ref [] in
  List.iter (fun (v : variable) ->
    if List.mem v.name !seen_names then
      add None ("Variabile duplicata: " ^ v.name);
    seen_names := v.name :: !seen_names;
    let vs = values v.domain in
    if vs = [] then add None ("Dominio vuoto: " ^ v.name);
    if has_duplicates vs then add None ("Valori duplicati: " ^ v.name);
    match v.domain with
    | Enumeration (name, labels) ->
        (match List.assoc_opt name !enums with
         | None -> enums := (name, labels) :: !enums
         | Some previous ->
             if previous <> labels then
               add None ("Dichiarazioni incompatibili del dominio: " ^ name))
    | Boolean _ | Integer _ -> ()) table.variables;
  let seen_ids = ref [] in
  List.iter (fun (r : row) ->
    if List.mem r.id !seen_ids then add (Some r.id) "Identificatore di riga duplicato";
    seen_ids := r.id :: !seen_ids) table.rows;
  if !errors <> [] then Error (List.rev !errors)
  else
    let fail message = raise (Invalid_expression message) in
    let require actual expected message =
      if actual <> expected then fail message
    in
    let rec infer = function
      | Literal v ->
          let typ = match v with
            | Bool_value _ -> T_bool
            | Int_value _ -> T_int
            | Enum_value (name, label) ->
                (match List.assoc_opt name !enums with
                 | None -> fail ("Dominio enumerativo sconosciuto: " ^ name)
                 | Some labels ->
                     if not (List.mem label labels) then
                       fail ("Etichetta sconosciuta: " ^ name ^ "." ^ label));
                T_enum name
          in
          { typ; node = Constant v }
      | Variable name ->
          (match List.find_opt (fun (v : variable) -> v.name = name) table.variables with
           | None -> fail ("Variabile sconosciuta: " ^ name)
           | Some v -> { typ = domain_type v.domain; node = Reference name })
      | Equal (a, b) ->
          let a = infer a in
          let b = infer b in
          require a.typ b.typ "Uguaglianza tra tipi diversi";
          { typ = T_bool; node = Eq (a, b) }
      | Less (a, b) ->
          let a = infer a in
          let b = infer b in
          require a.typ T_int "Il confronto stretto richiede interi";
          require b.typ T_int "Il confronto stretto richiede interi";
          { typ = T_bool; node = Lt (a, b) }
      | And (a, b) -> boolean_binary (fun a b -> Conjunction (a, b)) a b
      | Or (a, b) -> boolean_binary (fun a b -> Disjunction (a, b)) a b
      | Not a ->
          let a = infer a in
          require a.typ T_bool "Not richiede un booleano";
          { typ = T_bool; node = Negation a }
    and boolean_binary constructor a b =
      let a = infer a in
      let b = infer b in
      require a.typ T_bool "And/Or richiedono booleani";
      require b.typ T_bool "And/Or richiedono booleani";
      { typ = T_bool; node = constructor a b }
    in
    let rules = List.filter_map (fun (r : row) ->
      try
        let predicate = infer r.condition in
        require predicate.typ T_bool "La condizione deve essere booleana";
        Some { rid = r.id; predicate; result = r.action }
      with Invalid_expression message ->
        add (Some r.id) message;
        None) table.rows
    in
    if !errors <> [] then Error (List.rev !errors)
    else Ok { declarations = table.variables; rules = Array.of_list rules }

let as_bool = function Bool_value b -> b | _ -> assert false
let as_int = function Int_value n -> n | _ -> assert false

let rec eval env expression =
  match expression.node with
  | Constant v -> v
  | Reference name -> List.assoc name env
  | Eq (a, b) -> Bool_value (eval env a = eval env b)
  | Lt (a, b) -> Bool_value (as_int (eval env a) < as_int (eval env b))
  | Conjunction (a, b) -> Bool_value (as_bool (eval env a) && as_bool (eval env b))
  | Disjunction (a, b) -> Bool_value (as_bool (eval env a) || as_bool (eval env b))
  | Negation a -> Bool_value (not (as_bool (eval env a)))

let applicable env r = as_bool (eval env r.predicate)

type overlap_kind = Concordant | Discordant
type overlap = {
  first_row : string;
  second_row : string;
  kind : overlap_kind;
  witness : assignment;
}
type unselected_reason = Impossible_condition | Always_preceded
type unselected = { row_id : string; reason : unselected_reason }
type report = {
  assignment_count : int;
  uncovered_count : int;
  uncovered_example : assignment option;
  overlaps : overlap list;
  never_selected : unselected list;
}

let increment counter =
  if !counter = max_int then invalid_arg "Decision_table: conteggio oltre max_int";
  incr counter

let analyze checked =
  let n = Array.length checked.rules in
  let possible = Array.make n false in
  let selected = Array.make n false in
  let witnesses = Array.init n (fun _ -> Array.make n None) in
  let total = ref 0 in
  let uncovered = ref 0 in
  let example = ref None in
  let visit env =
    increment total;
    let matches = Array.map (applicable env) checked.rules in
    let first = ref None in
    for i = 0 to n - 1 do
      if matches.(i) then begin
        possible.(i) <- true;
        if !first = None then first := Some i;
        for j = i + 1 to n - 1 do
          if matches.(j) && witnesses.(i).(j) = None then
            witnesses.(i).(j) <- Some env
        done
      end
    done;
    match !first with
    | Some i -> selected.(i) <- true
    | None ->
        increment uncovered;
        if !example = None then example := Some env
  in
  let rec enumerate reversed = function
    | [] -> visit (List.rev reversed)
    | (v : variable) :: rest ->
        List.iter (fun value -> enumerate ((v.name, value) :: reversed) rest)
          (values v.domain)
  in
  enumerate [] checked.declarations;
  let overlaps = ref [] in
  let never_selected = ref [] in
  for i = 0 to n - 1 do
    let a = checked.rules.(i) in
    if not selected.(i) then
      never_selected := { row_id = a.rid;
        reason = if possible.(i) then Always_preceded else Impossible_condition }
        :: !never_selected;
    for j = i + 1 to n - 1 do
      match witnesses.(i).(j) with
      | None -> ()
      | Some witness ->
          let b = checked.rules.(j) in
          overlaps := { first_row = a.rid; second_row = b.rid;
            kind = if a.result = b.result then Concordant else Discordant;
            witness } :: !overlaps
    done
  done;
  { assignment_count = !total; uncovered_count = !uncovered;
    uncovered_example = !example; overlaps = List.rev !overlaps;
    never_selected = List.rev !never_selected }

type evaluation = No_match | Selected of { row_id : string; action : string }
type assignment_error =
  | Unknown_variable of string
  | Duplicate_binding of string
  | Missing_variable of string
  | Value_outside_domain of string * value

let evaluate checked assignment =
  let errors = ref [] in
  let seen = ref [] in
  List.iter (fun (name, value) ->
    if List.mem name !seen then errors := Duplicate_binding name :: !errors;
    seen := name :: !seen;
    match List.find_opt (fun (v : variable) -> v.name = name) checked.declarations with
    | None -> errors := Unknown_variable name :: !errors
    | Some v ->
        if not (List.mem value (values v.domain)) then
          errors := Value_outside_domain (name, value) :: !errors) assignment;
  List.iter (fun (v : variable) ->
    if not (List.mem v.name !seen) then
      errors := Missing_variable v.name :: !errors) checked.declarations;
  if !errors <> [] then Error (List.rev !errors)
  else
    let rec first i =
      if i = Array.length checked.rules then No_match
      else
        let r = checked.rules.(i) in
        if applicable assignment r then Selected { row_id = r.rid; action = r.result }
        else first (i + 1)
    in
    Ok (first 0)
