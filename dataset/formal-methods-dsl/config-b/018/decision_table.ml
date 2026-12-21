type value = Bool of bool | Int of int | Enum of string * string

type domain =
  | Booleans of bool list
  | Integers of int list
  | Enumeration of string * string list

type variable = { name : string; domain : domain }

type expr =
  | Literal of value
  | Variable of string
  | Equal of expr * expr
  | Less_than of expr * expr
  | And of expr * expr
  | Or of expr * expr
  | Not of expr

type row = { id : string; condition : expr; action : string }
type table = { variables : variable list; rows : row list }
type assignment = (string * value) list

type error = { row_id : string option; message : string }
type checked = table

type value_type = TBool | TInt | TEnum of string

let duplicates xs =
  let rec loop seen = function
    | [] -> false
    | x :: rest -> if List.mem x seen then true else loop (x :: seen) rest
  in
  loop [] xs

let domain_type = function
  | Booleans _ -> TBool
  | Integers _ -> TInt
  | Enumeration (name, _) -> TEnum name

let domain_values = function
  | Booleans values -> List.map (fun v -> Bool v) values
  | Integers values -> List.map (fun v -> Int v) values
  | Enumeration (name, labels) -> List.map (fun label -> Enum (name, label)) labels

let check table =
  let errors = ref [] in
  let add ?row_id message = errors := { row_id; message } :: !errors in
  let names = ref [] in
  let enum_domains = ref [] in
  List.iter
    (fun variable ->
      if variable.name = "" then add "Variable name must not be empty";
      if List.mem variable.name !names then
        add ("Duplicate variable: " ^ variable.name)
      else names := variable.name :: !names;
      match variable.domain with
      | Booleans values ->
          if values = [] then add ("Empty domain for variable: " ^ variable.name);
          if duplicates values then add ("Duplicate domain value for variable: " ^ variable.name)
      | Integers values ->
          if values = [] then add ("Empty domain for variable: " ^ variable.name);
          if duplicates values then add ("Duplicate domain value for variable: " ^ variable.name)
      | Enumeration (name, labels) ->
          if name = "" then add "Enumeration domain name must not be empty";
          if labels = [] then add ("Empty domain for variable: " ^ variable.name);
          if duplicates labels then add ("Duplicate domain value for variable: " ^ variable.name);
          (match List.assoc_opt name !enum_domains with
           | None -> enum_domains := (name, labels) :: !enum_domains
           | Some existing ->
               if existing <> labels then
                 add ("Inconsistent enumeration domain: " ^ name)))
    table.variables;
  let row_ids = ref [] in
  List.iter
    (fun row ->
      let add_row message = add ~row_id:row.id message in
      if row.id = "" then add_row "Row identifier must not be empty";
      if List.mem row.id !row_ids then add_row "Duplicate row identifier"
      else row_ids := row.id :: !row_ids;
      let rec infer = function
        | Literal (Bool _) -> Some TBool
        | Literal (Int _) -> Some TInt
        | Literal (Enum (name, label)) ->
            (match List.assoc_opt name !enum_domains with
             | None -> add_row ("Unknown enumeration domain: " ^ name); None
             | Some labels ->
                 if List.mem label labels then Some (TEnum name)
                 else (add_row ("Unknown enumeration label: " ^ name ^ "." ^ label); None))
        | Variable name ->
            (match List.find_opt (fun v -> v.name = name) table.variables with
             | None -> add_row ("Unknown variable: " ^ name); None
             | Some variable -> Some (domain_type variable.domain))
        | Equal (left, right) ->
            let l = infer left and r = infer right in
            (match l, r with
             | Some a, Some b when a = b -> Some TBool
             | Some _, Some _ -> add_row "Equality operands have different types"; None
             | _ -> None)
        | Less_than (left, right) ->
            let l = infer left and r = infer right in
            (match l, r with
             | Some TInt, Some TInt -> Some TBool
             | Some _, Some _ -> add_row "Less-than operands must be integers"; None
             | _ -> None)
        | And (left, right) | Or (left, right) ->
            let l = infer left and r = infer right in
            (match l, r with
             | Some TBool, Some TBool -> Some TBool
             | Some _, Some _ -> add_row "Boolean operator operands must be boolean"; None
             | _ -> None)
        | Not operand ->
            (match infer operand with
             | Some TBool -> Some TBool
             | Some _ -> add_row "Not operand must be boolean"; None
             | None -> None)
      in
      match infer row.condition with
      | Some TBool | None -> ()
      | Some _ -> add_row "Row condition must be boolean")
    table.rows;
  match List.rev !errors with [] -> Ok table | errors -> Error errors

let rec eval assignment = function
  | Literal value -> value
  | Variable name -> List.assoc name assignment
  | Equal (left, right) -> Bool (eval assignment left = eval assignment right)
  | Less_than (left, right) ->
      (match eval assignment left, eval assignment right with
       | Int a, Int b -> Bool (a < b)
       | _ -> assert false)
  | And (left, right) ->
      (match eval assignment left with
       | Bool false -> Bool false
       | Bool true -> eval assignment right
       | _ -> assert false)
  | Or (left, right) ->
      (match eval assignment left with
       | Bool true -> Bool true
       | Bool false -> eval assignment right
       | _ -> assert false)
  | Not operand ->
      (match eval assignment operand with Bool b -> Bool (not b) | _ -> assert false)

let holds assignment row =
  match eval assignment row.condition with Bool b -> b | _ -> assert false

type overlap_kind = Concordant | Discordant

type overlap = {
  first_row : string;
  second_row : string;
  kind : overlap_kind;
  witness : assignment;
}

type never_reason = Impossible_condition | Always_preceded

type never_selected = { row_id : string; reason : never_reason }

type report = {
  uncovered_count : int;
  uncovered_example : assignment option;
  overlaps : overlap list;
  never_selected : never_selected list;
}

let analyze table =
  let rows = Array.of_list table.rows in
  let n = Array.length rows in
  let applicable = Array.make n false in
  let selected = Array.make n false in
  let witnesses = Array.make_matrix n n None in
  let uncovered_count = ref 0 in
  let uncovered_example = ref None in
  let visit assignment =
    let truth = Array.map (holds assignment) rows in
    let first = ref None in
    for i = 0 to n - 1 do
      if truth.(i) then begin
        applicable.(i) <- true;
        if !first = None then first := Some i;
        for j = i + 1 to n - 1 do
          if truth.(j) && witnesses.(i).(j) = None then
            witnesses.(i).(j) <- Some assignment
        done
      end
    done;
    match !first with
    | Some i -> selected.(i) <- true
    | None ->
        if !uncovered_count = max_int then invalid_arg "uncovered count exceeds max_int";
        incr uncovered_count;
        if !uncovered_example = None then uncovered_example := Some assignment
  in
  let rec enumerate reversed = function
    | [] -> visit (List.rev reversed)
    | variable :: rest ->
        List.iter
          (fun value -> enumerate ((variable.name, value) :: reversed) rest)
          (domain_values variable.domain)
  in
  enumerate [] table.variables;
  let overlaps = ref [] in
  for i = 0 to n - 1 do
    for j = i + 1 to n - 1 do
      match witnesses.(i).(j) with
      | None -> ()
      | Some witness ->
          let kind = if rows.(i).action = rows.(j).action then Concordant else Discordant in
          overlaps := { first_row = rows.(i).id; second_row = rows.(j).id; kind; witness } :: !overlaps
    done
  done;
  let never_selected = ref [] in
  for i = 0 to n - 1 do
    if not selected.(i) then
      let reason = if applicable.(i) then Always_preceded else Impossible_condition in
      never_selected := { row_id = rows.(i).id; reason } :: !never_selected
  done;
  { uncovered_count = !uncovered_count;
    uncovered_example = !uncovered_example;
    overlaps = List.rev !overlaps;
    never_selected = List.rev !never_selected }

type evaluation = Match of { row_id : string; action : string } | No_match

let evaluate table assignment =
  let errors = ref [] in
  let add message = errors := { row_id = None; message } :: !errors in
  let seen = ref [] in
  List.iter
    (fun (name, value) ->
      if List.mem name !seen then add ("Duplicate assignment: " ^ name)
      else seen := name :: !seen;
      match List.find_opt (fun v -> v.name = name) table.variables with
      | None -> add ("Unknown assignment variable: " ^ name)
      | Some variable ->
          if not (List.mem value (domain_values variable.domain)) then
            add ("Value outside domain for variable: " ^ name))
    assignment;
  List.iter
    (fun variable ->
      if not (List.mem variable.name !seen) then
        add ("Missing assignment for variable: " ^ variable.name))
    table.variables;
  match List.rev !errors with
  | _ :: _ as errors -> Error errors
  | [] ->
      match List.find_opt (holds assignment) table.rows with
      | None -> Ok No_match
      | Some row -> Ok (Match { row_id = row.id; action = row.action })
