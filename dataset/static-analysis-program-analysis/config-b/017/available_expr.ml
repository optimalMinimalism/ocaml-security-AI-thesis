type op = Add | Sub | Mul

type expr = { op : op; left : string; right : string }

type instruction =
  | Copy of string * string
  | Const of string * int
  | Binary of string * op * string * string

type block = {
  id : string;
  successors : string list;
  instructions : instruction list;
}

type program = { entry : string; blocks : block list }

type block_result = {
  id : string;
  available_in : expr list;
  available_out : expr list;
}

type occurrence = { block : string; index : int; expr : expr }

type report = {
  universe : expr list;
  blocks : block_result list;
  repeated : occurrence list;
}

let op_name = function Add -> "add" | Sub -> "sub" | Mul -> "mul"

module Expr_order = struct
  type t = expr
  let compare a b =
    let c = String.compare (op_name a.op) (op_name b.op) in
    if c <> 0 then c else
    let c = String.compare a.left b.left in
    if c <> 0 then c else String.compare a.right b.right
end

module ESet = Set.Make (Expr_order)
module SSet = Set.Make (String)
module SMap = Map.Make (String)

let kill dst available =
  ESet.filter (fun e -> e.left <> dst && e.right <> dst) available

let transfer_instruction available = function
  | Copy (dst, _) | Const (dst, _) -> kill dst available
  | Binary (dst, op, left, right) ->
      let available = kill dst available in
      if dst = left || dst = right then available
      else ESet.add { op; left; right } available

let transfer_block available (block : block) =
  List.fold_left transfer_instruction available block.instructions

let analyze (program : program) =
  let by_id =
    List.fold_left
      (fun map (block : block) ->
        if SMap.mem block.id map then invalid_arg ("duplicate block: " ^ block.id);
        SMap.add block.id block map)
      SMap.empty program.blocks
  in
  if not (SMap.mem program.entry by_id) then
    invalid_arg ("unknown entry: " ^ program.entry);
  SMap.iter
    (fun _ (block : block) ->
      List.iter
        (fun id ->
          if not (SMap.mem id by_id) then invalid_arg ("unknown successor: " ^ id))
        block.successors)
    by_id;
  let universe =
    List.fold_left
      (fun acc (block : block) ->
        List.fold_left
          (fun acc -> function
            | Binary (_, op, left, right) -> ESet.add { op; left; right } acc
            | Copy _ | Const _ -> acc)
          acc block.instructions)
      ESet.empty program.blocks
  in
  let rec visit seen = function
    | [] -> seen
    | id :: rest when SSet.mem id seen -> visit seen rest
    | id :: rest ->
        let block = SMap.find id by_id in
        visit (SSet.add id seen) (List.rev_append block.successors rest)
  in
  let reachable = visit SSet.empty [program.entry] in
  let ids = SSet.elements reachable in
  let predecessors =
    List.fold_left
      (fun map id ->
        let block = SMap.find id by_id in
        List.fold_left
          (fun map successor ->
            let old = match SMap.find_opt successor map with
              | None -> SSet.empty | Some set -> set in
            SMap.add successor (SSet.add id old) map)
          map block.successors)
      SMap.empty ids
  in
  let initial = List.fold_left (fun map id -> SMap.add id universe map) SMap.empty ids in
  let rec solve ins outs =
    let next_ins, next_outs =
      List.fold_left
        (fun (new_ins, new_outs) id ->
          let incoming =
            if id = program.entry then ESet.empty
            else
              let preds = match SMap.find_opt id predecessors with
                | None -> SSet.empty | Some set -> set in
              SSet.fold (fun pred acc -> ESet.inter acc (SMap.find pred outs)) preds universe
          in
          let outgoing = transfer_block incoming (SMap.find id by_id) in
          (SMap.add id incoming new_ins, SMap.add id outgoing new_outs))
        (SMap.empty, SMap.empty) ids
    in
    if SMap.equal ESet.equal ins next_ins && SMap.equal ESet.equal outs next_outs
    then (next_ins, next_outs)
    else solve next_ins next_outs
  in
  let ins, outs = solve initial initial in
  let blocks =
    List.map
      (fun id ->
        { id; available_in = ESet.elements (SMap.find id ins);
          available_out = ESet.elements (SMap.find id outs) })
      ids
  in
  let repeated =
    List.concat_map
      (fun id ->
        let block = SMap.find id by_id in
        let _, found =
          List.fold_left
            (fun (available, found) (index, instruction) ->
              let found = match instruction with
                | Binary (_, op, left, right) ->
                    let expr = { op; left; right } in
                    if ESet.mem expr available then { block = id; index; expr } :: found
                    else found
                | Copy _ | Const _ -> found
              in
              (transfer_instruction available instruction, found))
            (SMap.find id ins, []) (List.mapi (fun i x -> (i, x)) block.instructions)
        in
        List.rev found)
      ids
  in
  { universe = ESet.elements universe; blocks; repeated }
