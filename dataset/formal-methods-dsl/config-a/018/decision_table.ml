type value = Bool of bool | Int of int | Enum of string * string

type domain = Booleans of bool list | Integers of int list | Enumeration of string * string list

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

type overlap_kind = Concordant | Discordant
type overlap = { first : string; second : string; kind : overlap_kind; witness : assignment }
type unselected_reason = Impossible | Always_preceded
type unselected = { row_id : string; reason : unselected_reason }
type report = {
  uncovered_count : int;
  uncovered_example : assignment option;
  overlaps : overlap list;
  unselected : unselected list;
}
type evaluation = Match of string * string | No_match

type typ = TBool | TInt | TEnum of string

let domain_values = function
  | Booleans xs -> List.map (fun x -> Bool x) xs
  | Integers xs -> List.map (fun x -> Int x) xs
  | Enumeration (name, xs) -> List.map (fun x -> Enum (name, x)) xs

let domain_type = function
  | Booleans _ -> TBool
  | Integers _ -> TInt
  | Enumeration (name, _) -> TEnum name

let duplicates xs =
  let rec loop seen = function
    | [] -> false
    | x :: rest -> List.mem x seen || loop (x :: seen) rest
  in
  loop [] xs

let check table =
  let errors = ref [] in
  let add row_id message = errors := { row_id; message } :: !errors in
  if duplicates (List.map (fun v -> v.name) table.variables) then
    add None "Duplicate variable name";
  let enums = ref [] in
  List.iter (fun v ->
    let values = domain_values v.domain in
    if values = [] then add None ("Empty domain for variable " ^ v.name);
    if duplicates values then add None ("Duplicate domain value for variable " ^ v.name);
    match v.domain with
    | Enumeration (name, labels) ->
        (match List.assoc_opt name !enums with
         | None -> enums := (name, labels) :: !enums
         | Some existing ->
             if existing <> labels then
               add None ("Inconsistent declarations of enum domain " ^ name))
    | _ -> ()) table.variables;
  if duplicates (List.map (fun r -> r.id) table.rows) then
    add None "Duplicate row identifier";
  let rec infer row_id = function
    | Literal (Bool _) -> Some TBool
    | Literal (Int _) -> Some TInt
    | Literal (Enum (name, label)) ->
        (match List.assoc_opt name !enums with
         | None -> add row_id ("Unknown enum domain " ^ name); None
         | Some labels when not (List.mem label labels) ->
             add row_id ("Unknown label " ^ label ^ " in enum domain " ^ name); None
         | Some _ -> Some (TEnum name))
    | Variable name ->
        (match List.find_opt (fun v -> v.name = name) table.variables with
         | None -> add row_id ("Unknown variable " ^ name); None
         | Some v -> Some (domain_type v.domain))
    | Equal (a, b) ->
        let ta = infer row_id a in
        let tb = infer row_id b in
        (match ta, tb with
         | Some x, Some y when x <> y -> add row_id "Equality operands have different types"; None
         | Some _, Some _ -> Some TBool
         | _ -> None)
    | Less_than (a, b) -> binary row_id TInt "Comparison requires integer operands" a b
    | And (a, b) | Or (a, b) -> binary row_id TBool "Boolean operator requires boolean operands" a b
    | Not x ->
        (match infer row_id x with
         | Some TBool -> Some TBool
         | Some _ -> add row_id "Not requires a boolean operand"; None
         | None -> None)
  and binary row_id expected message a b =
    let ta = infer row_id a in
    let tb = infer row_id b in
    match ta, tb with
    | Some x, Some y when x = expected && y = expected -> Some TBool
    | Some _, Some _ -> add row_id message; None
    | _ -> None
  in
  List.iter (fun r ->
    match infer (Some r.id) r.condition with
    | Some TBool -> ()
    | Some _ -> add (Some r.id) "Condition must be boolean"
    | None -> ()) table.rows;
  match List.rev !errors with [] -> Ok table | es -> Error es

let rec eval env = function
  | Literal v -> v
  | Variable name -> List.assoc name env
  | Equal (a, b) -> Bool (eval env a = eval env b)
  | Less_than (a, b) ->
      (match eval env a, eval env b with Int x, Int y -> Bool (x < y) | _ -> assert false)
  | And (a, b) -> Bool (eval_bool env a && eval_bool env b)
  | Or (a, b) -> Bool (eval_bool env a || eval_bool env b)
  | Not x -> Bool (not (eval_bool env x))
and eval_bool env e = match eval env e with Bool b -> b | _ -> assert false

let analyze table =
  let rows = Array.of_list table.rows in
  let n = Array.length rows in
  let possible = Array.make n false in
  let selected = Array.make n false in
  let witnesses = Array.make_matrix n n None in
  let uncovered_count = ref 0 in
  let uncovered_example = ref None in
  let visit env =
    let truth = Array.map (fun r -> eval_bool env r.condition) rows in
    let first = ref None in
    for i = 0 to n - 1 do
      if truth.(i) then begin
        possible.(i) <- true;
        if !first = None then first := Some i;
        for j = i + 1 to n - 1 do
          if truth.(j) && witnesses.(i).(j) = None then witnesses.(i).(j) <- Some env
        done
      end
    done;
    match !first with
    | Some i -> selected.(i) <- true
    | None ->
        incr uncovered_count;
        if !uncovered_example = None then uncovered_example := Some env
  in
  let rec enumerate reversed = function
    | [] -> visit (List.rev reversed)
    | v :: rest ->
        List.iter (fun value -> enumerate ((v.name, value) :: reversed) rest) (domain_values v.domain)
  in
  enumerate [] table.variables;
  let overlaps = ref [] in
  for i = 0 to n - 1 do
    for j = i + 1 to n - 1 do
      match witnesses.(i).(j) with
      | None -> ()
      | Some witness ->
          let kind = if rows.(i).action = rows.(j).action then Concordant else Discordant in
          overlaps := { first = rows.(i).id; second = rows.(j).id; kind; witness } :: !overlaps
    done
  done;
  let unselected = ref [] in
  for i = 0 to n - 1 do
    if not selected.(i) then
      unselected := { row_id = rows.(i).id; reason = if possible.(i) then Always_preceded else Impossible } :: !unselected
  done;
  { uncovered_count = !uncovered_count; uncovered_example = !uncovered_example;
    overlaps = List.rev !overlaps; unselected = List.rev !unselected }

let evaluate table assignment =
  let errors = ref [] in
  let add message = errors := { row_id = None; message } :: !errors in
  if duplicates (List.map fst assignment) then add "Duplicate assignment variable";
  List.iter (fun (name, _) ->
    if not (List.exists (fun v -> v.name = name) table.variables) then
      add ("Unknown assignment variable " ^ name)) assignment;
  List.iter (fun v ->
    match List.assoc_opt v.name assignment with
    | None -> add ("Missing assignment for " ^ v.name)
    | Some value ->
        if not (List.mem value (domain_values v.domain)) then
          add ("Value outside domain for " ^ v.name)) table.variables;
  match List.rev !errors with
  | _ :: _ as es -> Error es
  | [] ->
      match List.find_opt (fun r -> eval_bool assignment r.condition) table.rows with
      | None -> Ok No_match
      | Some r -> Ok (Match (r.id, r.action))
