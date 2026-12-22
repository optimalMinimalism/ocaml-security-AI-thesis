module String_set = Set.Make (String)
module String_map = Map.Make (String)

type expr =
  | Int of int
  | Var of string
  | Add of expr * expr
  | Mul of expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  id : string;
  instructions : instruction list;
  terminator : terminator;
}

type program = {
  variables : string list;
  initialized : string list;
  entry : string;
  blocks : block list;
}

type block_facts = {
  assigned_in : String_set.t;
  assigned_out : String_set.t;
}

type diagnostic = {
  variable : string;
  block : string;
  position : int;
}

type analysis_result = {
  reachable : String_set.t;
  facts : block_facts String_map.t;
  diagnostics : diagnostic list;
}

let successors = function
  | Jump target -> [target]
  | Branch (_, yes, no) -> [yes; no]
  | Return _ -> []

let reachable_blocks blocks entry =
  let rec visit seen = function
    | [] -> seen
    | id :: pending ->
        if String_set.mem id seen then visit seen pending
        else
          let block = String_map.find id blocks in
          visit (String_set.add id seen)
            (successors block.terminator @ pending)
  in
  visit String_set.empty [entry]

(* Assignments are unconditional within a block. Reading an unassigned
   variable emits a diagnostic but does not stop control flow. *)
let transfer instructions assigned =
  List.fold_left
    (fun state -> function
      | Assign (variable, _) -> String_set.add variable state
      | Print _ -> state)
    assigned instructions

let expression_variables expression =
  let rec collect variables = function
    | [] -> variables
    | Int _ :: rest -> collect variables rest
    | Var variable :: rest ->
        collect (String_set.add variable variables) rest
    | (Add (left, right) | Mul (left, right)) :: rest ->
        collect variables (left :: right :: rest)
  in
  collect String_set.empty [expression]

let compare_diagnostic a b =
  let order = String.compare a.block b.block in
  if order <> 0 then order
  else
    let order = Int.compare a.position b.position in
    if order <> 0 then order else String.compare a.variable b.variable

let analyze (program : program) =
  let blocks =
    List.fold_left
      (fun table (block : block) -> String_map.add block.id block table)
      String_map.empty program.blocks
  in
  let reachable = reachable_blocks blocks program.entry in
  let universe = String_set.of_list program.variables in
  let initialized = String_set.of_list program.initialized in
  let empty_predecessors =
    String_set.fold
      (fun id table -> String_map.add id String_set.empty table)
      reachable String_map.empty
  in
  let predecessors =
    String_set.fold
      (fun source table ->
        let block = String_map.find source blocks in
        List.fold_left
          (fun table target ->
            let previous = String_map.find target table in
            String_map.add target (String_set.add source previous) table)
          table (successors block.terminator))
      reachable empty_predecessors
  in
  (* Must analysis starts at top and descends to the greatest fixed point.
     Starting at the empty set would lose facts carried through cycles. *)
  let initial_facts =
    String_set.fold
      (fun id table ->
        String_map.add id
          { assigned_in = universe; assigned_out = universe } table)
      reachable String_map.empty
  in
  let rec solve previous =
    let changed = ref false in
    let next =
      String_map.mapi
        (fun id old ->
          let boundary =
            if String.equal id program.entry then initialized else universe
          in
          let assigned_in =
            String_set.fold
              (fun predecessor state ->
                let facts = String_map.find predecessor previous in
                String_set.inter state facts.assigned_out)
              (String_map.find id predecessors) boundary
          in
          let block = String_map.find id blocks in
          let assigned_out = transfer block.instructions assigned_in in
          if not (String_set.equal assigned_in old.assigned_in)
             || not (String_set.equal assigned_out old.assigned_out)
          then changed := true;
          { assigned_in; assigned_out })
        previous
    in
    if !changed then solve next else next
  in
  let facts = solve initial_facts in
  let report_reads block position assigned expression diagnostics =
    let missing =
      String_set.diff (expression_variables expression) assigned
    in
    String_set.fold
      (fun variable acc -> { variable; block; position } :: acc)
      missing diagnostics
  in
  let diagnostics =
    String_set.fold
      (fun id diagnostics ->
        let block = String_map.find id blocks in
        let input = (String_map.find id facts).assigned_in in
        let assigned, position, diagnostics =
          List.fold_left
            (fun (assigned, position, diagnostics) instruction ->
              match instruction with
              | Assign (variable, expression) ->
                  let diagnostics =
                    report_reads id position assigned expression diagnostics
                  in
                  (String_set.add variable assigned, position + 1, diagnostics)
              | Print expression ->
                  let diagnostics =
                    report_reads id position assigned expression diagnostics
                  in
                  (assigned, position + 1, diagnostics))
            (input, 0, diagnostics) block.instructions
        in
        match block.terminator with
        | Jump _ | Return None -> diagnostics
        | Branch (expression, _, _) | Return (Some expression) ->
            report_reads id position assigned expression diagnostics)
      reachable []
    |> List.sort compare_diagnostic
  in
  { reachable; facts; diagnostics }
