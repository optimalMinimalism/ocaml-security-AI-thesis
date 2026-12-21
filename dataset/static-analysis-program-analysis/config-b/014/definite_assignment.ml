module StringSet = Set.Make (String)
module StringMap = Map.Make (String)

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
  blocks : block list;
  entry : string;
  variables : string list;
  initialized : string list;
}

type block_sets = {
  in_set : StringSet.t;
  out_set : StringSet.t;
}

type diagnostic = {
  variable : string;
  block : string;
  position : int;
}

type analysis_result = {
  block_sets : block_sets StringMap.t;
  diagnostics : diagnostic list;
}

let set_of_list xs =
  List.fold_left (fun set x -> StringSet.add x set) StringSet.empty xs

let successors = function
  | Jump target -> [target]
  | Branch (_, yes, no) -> [yes; no]
  | Return _ -> []

let rec reads = function
  | Int _ -> StringSet.empty
  | Var name -> StringSet.singleton name
  | Add (left, right) | Mul (left, right) ->
      StringSet.union (reads left) (reads right)

let transfer block input =
  List.fold_left
    (fun assigned instruction ->
      match instruction with
      | Assign (name, _) -> StringSet.add name assigned
      | Print _ -> assigned)
    input block.instructions

let analyze program =
  let blocks =
    List.fold_left
      (fun map block -> StringMap.add block.id block map)
      StringMap.empty program.blocks
  in
  let rec reachable_from pending visited =
    match pending with
    | [] -> visited
    | id :: rest when StringSet.mem id visited -> reachable_from rest visited
    | id :: rest ->
        let block = StringMap.find id blocks in
        reachable_from (successors block.terminator @ rest) (StringSet.add id visited)
  in
  let reachable = reachable_from [program.entry] StringSet.empty in
  let predecessors =
    StringSet.fold
      (fun id map -> StringMap.add id StringSet.empty map)
      reachable StringMap.empty
  in
  let predecessors =
    StringSet.fold
      (fun id map ->
        let block = StringMap.find id blocks in
        List.fold_left
          (fun map target ->
            StringMap.update target
              (function
                | None -> Some (StringSet.singleton id)
                | Some previous -> Some (StringSet.add id previous))
              map)
          map (successors block.terminator))
      reachable predecessors
  in
  let universe = set_of_list program.variables in
  let initialized = set_of_list program.initialized in
  (* Must analysis starts at top and descends to the greatest fixed point. *)
  let initial =
    StringSet.fold
      (fun id map ->
        StringMap.add id { in_set = universe; out_set = universe } map)
      reachable StringMap.empty
  in
  let rec solve current =
    let changed = ref false in
    let next =
      StringSet.fold
        (fun id acc ->
          let incoming =
            StringSet.fold
              (fun pred intersection ->
                let pred_sets = StringMap.find pred current in
                StringSet.inter intersection pred_sets.out_set)
              (StringMap.find id predecessors) universe
          in
          let incoming =
            if String.equal id program.entry then
              StringSet.inter incoming initialized
            else incoming
          in
          let outgoing = transfer (StringMap.find id blocks) incoming in
          let previous = StringMap.find id current in
          if not (StringSet.equal previous.in_set incoming
                  && StringSet.equal previous.out_set outgoing) then
            changed := true;
          StringMap.add id { in_set = incoming; out_set = outgoing } acc)
        reachable StringMap.empty
    in
    if !changed then solve next else next
  in
  let block_sets = solve initial in
  let diagnostics =
    StringMap.fold
      (fun id sets accumulated ->
        let block = StringMap.find id blocks in
        let report position assigned expression accumulated =
          let missing = StringSet.diff (reads expression) assigned in
          StringSet.fold
            (fun variable acc -> { variable; block = id; position } :: acc)
            missing accumulated
        in
        let assigned, position, accumulated =
          List.fold_left
            (fun (assigned, position, acc) instruction ->
              match instruction with
              | Assign (name, expression) ->
                  let acc = report position assigned expression acc in
                  (StringSet.add name assigned, position + 1, acc)
              | Print expression ->
                  let acc = report position assigned expression acc in
                  (assigned, position + 1, acc))
            (sets.in_set, 0, accumulated) block.instructions
        in
        match block.terminator with
        | Jump _ | Return None -> accumulated
        | Branch (expression, _, _) | Return (Some expression) ->
            report position assigned expression accumulated)
      block_sets []
  in
  let compare_diagnostic a b =
    let c = String.compare a.block b.block in
    if c <> 0 then c
    else
      let c = Int.compare a.position b.position in
      if c <> 0 then c else String.compare a.variable b.variable
  in
  { block_sets; diagnostics = List.sort compare_diagnostic diagnostics }
