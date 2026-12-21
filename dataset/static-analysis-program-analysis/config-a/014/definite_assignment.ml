module String_set = Set.Make (String)
module String_map = Map.Make (String)

type expr = Int of int | Var of string | Add of expr * expr | Mul of expr * expr
type instruction = Assign of string * expr | Print of expr
type terminator = Jump of string | Branch of expr * string * string | Return of expr option
type block = { id : string; instructions : instruction list; terminator : terminator }
type program = {
  blocks : block list;
  entry : string;
  variables : string list;
  initialized : string list;
}
type block_state = { in_set : String_set.t; out_set : String_set.t }
type diagnostic = { variable : string; block : string; position : int }
type analysis_result = { states : block_state String_map.t; diagnostics : diagnostic list }

let set_of_list xs = List.fold_left (fun s x -> String_set.add x s) String_set.empty xs

let successors = function
  | Jump target -> [target]
  | Branch (_, left, right) -> [left; right]
  | Return _ -> []

let rec reads = function
  | Int _ -> String_set.empty
  | Var v -> String_set.singleton v
  | Add (a, b) | Mul (a, b) -> String_set.union (reads a) (reads b)

let transfer input instructions =
  List.fold_left (fun assigned -> function
    | Assign (v, _) -> String_set.add v assigned
    | Print _ -> assigned) input instructions

let analyze program =
  let blocks = List.fold_left (fun m b -> String_map.add b.id b m)
      String_map.empty program.blocks in
  let rec visit seen = function
    | [] -> seen
    | id :: rest when String_set.mem id seen -> visit seen rest
    | id :: rest ->
        let block = String_map.find id blocks in
        visit (String_set.add id seen) (successors block.terminator @ rest)
  in
  let reachable = visit String_set.empty [program.entry] in
  let predecessors = String_set.fold (fun id acc ->
    let block = String_map.find id blocks in
    List.fold_left (fun acc target ->
      let previous = match String_map.find_opt target acc with
        | Some s -> s | None -> String_set.empty in
      String_map.add target (String_set.add id previous) acc
    ) acc (successors block.terminator)
  ) reachable String_map.empty in
  let universe = set_of_list program.variables in
  let initial = set_of_list program.initialized in
  let states = ref (String_set.fold (fun id m ->
    String_map.add id { in_set = universe; out_set = universe } m
  ) reachable String_map.empty) in
  let changed = ref true in
  while !changed do
    changed := false;
    String_set.iter (fun id ->
      let preds = match String_map.find_opt id predecessors with
        | Some s -> s | None -> String_set.empty in
      let input = String_set.fold (fun pred acc ->
        String_set.inter acc (String_map.find pred !states).out_set
      ) preds (if id = program.entry then initial else universe) in
      let block = String_map.find id blocks in
      let output = transfer input block.instructions in
      let old = String_map.find id !states in
      if not (String_set.equal input old.in_set && String_set.equal output old.out_set) then begin
        changed := true;
        states := String_map.add id { in_set = input; out_set = output } !states
      end
    ) reachable
  done;
  let diagnostics = ref [] in
  String_set.iter (fun id ->
    let block = String_map.find id blocks in
    let assigned = ref (String_map.find id !states).in_set in
    let report position expr =
      String_set.iter (fun variable ->
        if not (String_set.mem variable !assigned) then
          diagnostics := { variable; block = id; position } :: !diagnostics
      ) (reads expr)
    in
    List.iteri (fun position instruction -> match instruction with
      | Assign (variable, expr) ->
          report position expr;
          assigned := String_set.add variable !assigned
      | Print expr -> report position expr
    ) block.instructions;
    let position = List.length block.instructions in
    match block.terminator with
    | Jump _ | Return None -> ()
    | Branch (expr, _, _) | Return (Some expr) -> report position expr
  ) reachable;
  let compare_diagnostic a b =
    let c = String.compare a.block b.block in
    if c <> 0 then c else
    let c = Int.compare a.position b.position in
    if c <> 0 then c else String.compare a.variable b.variable
  in
  { states = !states; diagnostics = List.sort compare_diagnostic !diagnostics }
