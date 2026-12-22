type enum_domain = { name : string; labels : string list }

type domain =
  | Boolean
  | Integer of int list
  | Enumeration of string

type variable = { name : string; domain : domain }

type expr =
  | Bool of bool
  | Int of int
  | Label of string * string
  | Var of string
  | Eq of expr * expr
  | Lt of expr * expr
  | And of expr * expr
  | Or of expr * expr
  | Not of expr

type row = { id : string; condition : expr; action : string }

type table = {
  enums : enum_domain list;
  variables : variable list;
  rows : row list;
}

type error_kind = Declaration | Typing

type check_error = {
  kind : error_kind;
  row_id : string option;
  message : string;
}

type value =
  | Boolean_value of bool
  | Integer_value of int
  | Enum_value of string * string

type assignment = (string * value) list

type value_type = Boolean_type | Integer_type | Enum_type of string

(* Questi nodi vengono costruiti soltanto dopo i controlli locali di tipo.
   I riferimenti alle variabili sono compilati in indici. *)
type node =
  | Constant of value
  | Reference of int
  | Equal of node * node
  | Less of node * node
  | Conjunction of node * node
  | Disjunction of node * node
  | Negation of node

type compiled_variable = {
  variable_name : string;
  values : value array;
}

type compiled_row = {
  identifier : string;
  predicate : node;
  action_text : string;
}

type checked = {
  declarations : compiled_variable array;
  rules : compiled_row array;
}

type check_result = (checked, check_error list) result

let check (table : table) : check_result =
  let errors = ref [] in
  let report kind row_id message =
    errors := { kind; row_id; message } :: !errors
  in
  let declaration message = report Declaration None message in
  let enum_seen = Hashtbl.create 16 in
  List.iter
    (fun (d : enum_domain) ->
      if Hashtbl.mem enum_seen d.name then
        declaration ("Dominio enumerativo duplicato: " ^ d.name)
      else Hashtbl.add enum_seen d.name d.labels;
      if d.labels = [] then
        declaration ("Dominio enumerativo vuoto: " ^ d.name);
      let seen = Hashtbl.create 16 in
      List.iter
        (fun label ->
          if Hashtbl.mem seen label then
            declaration ("Etichetta duplicata in " ^ d.name ^ ": " ^ label)
          else Hashtbl.add seen label ())
        d.labels)
    table.enums;
  let variable_seen = Hashtbl.create 16 in
  let declarations =
    Array.of_list
      (List.mapi
         (fun index (v : variable) ->
           let ty, values =
             match v.domain with
             | Boolean ->
                 (Boolean_type, [ Boolean_value false; Boolean_value true ])
             | Integer numbers ->
                 if numbers = [] then
                   declaration ("Dominio intero vuoto: " ^ v.name);
                 let seen = Hashtbl.create 16 in
                 List.iter
                   (fun n ->
                     if Hashtbl.mem seen n then
                       declaration
                         ("Valore intero duplicato in " ^ v.name ^ ": "
                          ^ string_of_int n)
                     else Hashtbl.add seen n ())
                   numbers;
                 (Integer_type, List.map (fun n -> Integer_value n) numbers)
             | Enumeration domain ->
                 let labels =
                   match Hashtbl.find_opt enum_seen domain with
                   | Some labels -> labels
                   | None ->
                       declaration
                         ("Dominio sconosciuto per " ^ v.name ^ ": " ^ domain);
                       []
                 in
                 (Enum_type domain,
                  List.map (fun label -> Enum_value (domain, label)) labels)
           in
           if Hashtbl.mem variable_seen v.name then
             declaration ("Variabile duplicata: " ^ v.name)
           else Hashtbl.add variable_seen v.name (index, ty);
           { variable_name = v.name; values = Array.of_list values })
         table.variables)
  in
  let type_name = function
    | Boolean_type -> "booleano"
    | Integer_type -> "intero"
    | Enum_type name -> "enumerazione " ^ name
  in
  let rec infer row_id expression =
    let bad message = report Typing (Some row_id) message in
    let binary left right build expected result_type =
      let l = infer row_id left in
      let r = infer row_id right in
      let valid = function
        | None -> false
        | Some (_, ty) ->
            if ty = expected then true
            else (
              bad ("Atteso " ^ type_name expected ^ ", trovato " ^ type_name ty);
              false)
      in
      let lv = valid l in
      let rv = valid r in
      match l, r with
      | Some (ln, _), Some (rn, _) when lv && rv ->
          Some (build ln rn, result_type)
      | _ -> None
    in
    match expression with
    | Bool b -> Some (Constant (Boolean_value b), Boolean_type)
    | Int n -> Some (Constant (Integer_value n), Integer_type)
    | Label (domain, label) ->
        (match Hashtbl.find_opt enum_seen domain with
         | None -> bad ("Dominio enumerativo sconosciuto: " ^ domain); None
         | Some labels ->
             if List.mem label labels then
               Some (Constant (Enum_value (domain, label)), Enum_type domain)
             else (bad ("Etichetta sconosciuta: " ^ domain ^ "." ^ label); None))
    | Var name ->
        (match Hashtbl.find_opt variable_seen name with
         | Some (index, ty) -> Some (Reference index, ty)
         | None -> bad ("Variabile sconosciuta: " ^ name); None)
    | Eq (left, right) ->
        let l = infer row_id left in
        let r = infer row_id right in
        (match l, r with
         | Some (ln, lt), Some (rn, rt) ->
             if lt = rt then Some (Equal (ln, rn), Boolean_type)
             else (
               bad ("Uguaglianza tra tipi diversi: " ^ type_name lt ^ " e "
                    ^ type_name rt);
               None)
         | _ -> None)
    | Lt (left, right) ->
        binary left right (fun l r -> Less (l, r)) Integer_type Boolean_type
    | And (left, right) ->
        binary left right (fun l r -> Conjunction (l, r)) Boolean_type Boolean_type
    | Or (left, right) ->
        binary left right (fun l r -> Disjunction (l, r)) Boolean_type Boolean_type
    | Not operand ->
        (match infer row_id operand with
         | Some (node, Boolean_type) -> Some (Negation node, Boolean_type)
         | Some (_, ty) ->
             bad ("Not richiede un booleano, trovato " ^ type_name ty); None
         | None -> None)
  in
  let row_seen = Hashtbl.create 16 in
  let compiled =
    List.map
      (fun (r : row) ->
        if Hashtbl.mem row_seen r.id then
          report Declaration (Some r.id) ("Identificatore di riga duplicato: " ^ r.id)
        else Hashtbl.add row_seen r.id ();
        match infer r.id r.condition with
        | Some (predicate, Boolean_type) ->
            Some { identifier = r.id; predicate; action_text = r.action }
        | Some (_, ty) ->
            report Typing (Some r.id)
              ("La condizione deve essere booleana, trovato " ^ type_name ty);
            None
        | None -> None)
      table.rows
  in
  match List.rev !errors with
  | _ :: _ as errors -> Error errors
  | [] ->
      let rules = Array.of_list (List.filter_map (fun x -> x) compiled) in
      Ok { declarations; rules }

let boolean = function
  | Boolean_value b -> b
  | _ -> invalid_arg "Decision_table: invariante interna booleana"

let integer = function
  | Integer_value n -> n
  | _ -> invalid_arg "Decision_table: invariante interna intera"

let rec eval values = function
  | Constant value -> value
  | Reference index -> values.(index)
  | Equal (left, right) -> Boolean_value (eval values left = eval values right)
  | Less (left, right) ->
      Boolean_value (integer (eval values left) < integer (eval values right))
  | Conjunction (left, right) ->
      Boolean_value (boolean (eval values left) && boolean (eval values right))
  | Disjunction (left, right) ->
      Boolean_value (boolean (eval values left) || boolean (eval values right))
  | Negation operand -> Boolean_value (not (boolean (eval values operand)))

let applies values rule = boolean (eval values rule.predicate)

let assignment_of_values table values =
  Array.to_list
    (Array.mapi
       (fun index declaration -> (declaration.variable_name, values.(index)))
       table.declarations)

type coverage = {
  uncovered_count : int;
  minimum_uncovered : assignment option;
}

type overlap_kind = Concordant | Discordant

type overlap = {
  first_row : string;
  second_row : string;
  kind : overlap_kind;
  witness : assignment;
}

type never_reason = Impossible_condition | Always_preceded

type never_selected = { row_id : string; reason : never_reason }

type row_statistics = {
  row_id : string;
  applicable_count : int;
  selected_count : int;
}

type analysis_result = {
  assignment_count : int;
  coverage : coverage;
  overlaps : overlap list;
  never_selected : never_selected list;
  statistics : row_statistics list;
}

let analyze (table : checked) : analysis_result =
  let total =
    Array.fold_left
      (fun product declaration ->
        let size = Array.length declaration.values in
        if product > max_int / size then
          invalid_arg "Decision_table.analyze: prodotto dei domini troppo grande";
        product * size)
      1 table.declarations
  in
  let n = Array.length table.rules in
  let applicable = Array.make n 0 in
  let selected = Array.make n 0 in
  let witnesses = Hashtbl.create 16 in
  let uncovered = ref 0 in
  let minimum = ref None in
  let values = Array.make (Array.length table.declarations) (Boolean_value false) in
  let visit () =
    (* Si valutano tutte le condizioni, senza applicare qui la priorita'. *)
    let truth = Array.map (applies values) table.rules in
    let first = ref None in
    Array.iteri
      (fun index holds ->
        if holds then (
          applicable.(index) <- applicable.(index) + 1;
          if !first = None then first := Some index))
      truth;
    (match !first with
     | None ->
         incr uncovered;
         if !minimum = None then
           minimum := Some (assignment_of_values table values)
     | Some index -> selected.(index) <- selected.(index) + 1);
    for i = 0 to n - 1 do
      if truth.(i) then
        for j = i + 1 to n - 1 do
          if truth.(j) && not (Hashtbl.mem witnesses (i, j)) then
            Hashtbl.add witnesses (i, j) (assignment_of_values table values)
        done
    done
  in
  let rec enumerate index =
    if index = Array.length table.declarations then visit ()
    else
      Array.iter
        (fun value -> values.(index) <- value; enumerate (index + 1))
        table.declarations.(index).values
  in
  enumerate 0;
  let overlaps = ref [] in
  for i = 0 to n - 1 do
    for j = i + 1 to n - 1 do
      match Hashtbl.find_opt witnesses (i, j) with
      | None -> ()
      | Some witness ->
          let left = table.rules.(i) in
          let right = table.rules.(j) in
          let kind =
            if left.action_text = right.action_text then Concordant else Discordant
          in
          overlaps :=
            { first_row = left.identifier; second_row = right.identifier;
              kind; witness } :: !overlaps
    done
  done;
  let never_selected = ref [] in
  let statistics = ref [] in
  Array.iteri
    (fun index rule ->
      statistics :=
        { row_id = rule.identifier; applicable_count = applicable.(index);
          selected_count = selected.(index) } :: !statistics;
      if selected.(index) = 0 then (
        let reason =
          if applicable.(index) = 0 then Impossible_condition else Always_preceded
        in
        never_selected := { row_id = rule.identifier; reason } :: !never_selected))
    table.rules;
  { assignment_count = total;
    coverage = { uncovered_count = !uncovered; minimum_uncovered = !minimum };
    overlaps = List.rev !overlaps;
    never_selected = List.rev !never_selected;
    statistics = List.rev !statistics }

type assignment_error =
  | Unknown_variable of string
  | Duplicate_binding of string
  | Missing_variable of string
  | Invalid_value of string * value

type selection =
  | Selected of { row_id : string; action : string }
  | No_match

type evaluation_result = (selection, assignment_error list) result

let evaluate (table : checked) (assignment : assignment) : evaluation_result =
  let declarations = Hashtbl.create 16 in
  Array.iteri
    (fun index declaration ->
      Hashtbl.add declarations declaration.variable_name (index, declaration.values))
    table.declarations;
  let seen = Hashtbl.create 16 in
  let errors = ref [] in
  let add error = errors := error :: !errors in
  let values = Array.make (Array.length table.declarations) (Boolean_value false) in
  List.iter
    (fun (name, value) ->
      if Hashtbl.mem seen name then add (Duplicate_binding name)
      else Hashtbl.add seen name ();
      match Hashtbl.find_opt declarations name with
      | None -> add (Unknown_variable name)
      | Some (index, domain) ->
          if Array.exists (( = ) value) domain then values.(index) <- value
          else add (Invalid_value (name, value)))
    assignment;
  Array.iter
    (fun declaration ->
      if not (Hashtbl.mem seen declaration.variable_name) then
        add (Missing_variable declaration.variable_name))
    table.declarations;
  match List.rev !errors with
  | _ :: _ as errors -> Error errors
  | [] ->
      let rec first index =
        if index = Array.length table.rules then No_match
        else
          let rule = table.rules.(index) in
          if applies values rule then
            Selected { row_id = rule.identifier; action = rule.action_text }
          else first (index + 1)
      in
      Ok (first 0)
