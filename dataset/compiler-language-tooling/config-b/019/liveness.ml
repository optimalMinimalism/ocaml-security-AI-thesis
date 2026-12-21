module VarSet = Set.Make (String)

type binop = Add | Sub | Mul
type expr = Const of int | Var of string | Binop of binop * expr * expr
type instruction = Assign of string * expr | Print of expr
type terminator = Jump of string | Branch of expr * string * string | Return of expr option

type block = {
  label : string;
  instructions : instruction list;
  terminator : terminator;
}

type func = { entry : string; blocks : block list }

type instruction_liveness = {
  index : int;
  live_before : VarSet.t;
  live_after : VarSet.t;
}

type block_report = {
  label : string;
  reachable : bool;
  predecessors : string list;
  successors : string list;
  use : VarSet.t;
  def : VarSet.t;
  live_in : VarSet.t option;
  live_out : VarSet.t option;
  instruction_liveness : instruction_liveness list option;
}

type report = {
  blocks : block_report list;
  dead_assignments : (string * int) list;
}

let rec expr_vars = function
  | Const _ -> VarSet.empty
  | Var name -> VarSet.singleton name
  | Binop (_, left, right) -> VarSet.union (expr_vars left) (expr_vars right)

let terminator_vars = function
  | Jump _ | Return None -> VarSet.empty
  | Branch (expr, _, _) | Return (Some expr) -> expr_vars expr

let successors = function
  | Jump label -> [label]
  | Branch (_, yes, no) -> if yes = no then [yes] else [yes; no]
  | Return _ -> []

let use_def block =
  let use, def =
    List.fold_left
      (fun (use, def) instruction ->
        match instruction with
        | Assign (name, expr) ->
            (VarSet.union use (VarSet.diff (expr_vars expr) def),
             VarSet.add name def)
        | Print expr ->
            (VarSet.union use (VarSet.diff (expr_vars expr) def), def))
      (VarSet.empty, VarSet.empty) block.instructions
  in
  (VarSet.union use (VarSet.diff (terminator_vars block.terminator) def), def)

let transfer instruction live_after =
  match instruction with
  | Assign (name, expr) ->
      VarSet.union (expr_vars expr) (VarSet.remove name live_after)
  | Print expr -> VarSet.union (expr_vars expr) live_after

let analyze (func : func) =
  let blocks = Hashtbl.create (List.length func.blocks) in
  List.iter
    (fun (block : block) ->
      if Hashtbl.mem blocks block.label then invalid_arg "duplicate block label";
      Hashtbl.add blocks block.label block)
    func.blocks;
  if not (Hashtbl.mem blocks func.entry) then invalid_arg "entry block does not exist";
  List.iter
    (fun (block : block) ->
      List.iter
        (fun label ->
          if not (Hashtbl.mem blocks label) then invalid_arg "successor block does not exist")
        (successors block.terminator))
    func.blocks;
  let reachable = Hashtbl.create (List.length func.blocks) in
  let rec visit = function
    | [] -> ()
    | label :: rest ->
        if Hashtbl.mem reachable label then visit rest
        else begin
          Hashtbl.add reachable label ();
          let block = Hashtbl.find blocks label in
          visit (List.rev_append (successors block.terminator) rest)
        end
  in
  visit [func.entry];
  let uses_defs = Hashtbl.create (List.length func.blocks) in
  let live_ins = Hashtbl.create (List.length func.blocks) in
  let live_outs = Hashtbl.create (List.length func.blocks) in
  List.iter
    (fun (block : block) ->
      Hashtbl.add uses_defs block.label (use_def block);
      if Hashtbl.mem reachable block.label then begin
        Hashtbl.add live_ins block.label VarSet.empty;
        Hashtbl.add live_outs block.label VarSet.empty
      end)
    func.blocks;
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter
      (fun (block : block) ->
        if Hashtbl.mem reachable block.label then begin
          let out =
            List.fold_left
              (fun acc successor -> VarSet.union acc (Hashtbl.find live_ins successor))
              VarSet.empty (successors block.terminator)
          in
          let use, def = Hashtbl.find uses_defs block.label in
          let input = VarSet.union use (VarSet.diff out def) in
          if not (VarSet.equal input (Hashtbl.find live_ins block.label))
             || not (VarSet.equal out (Hashtbl.find live_outs block.label))
          then begin
            changed := true;
            Hashtbl.replace live_ins block.label input;
            Hashtbl.replace live_outs block.label out
          end
        end)
      (List.rev func.blocks)
  done;
  let dead_rev = ref [] in
  let reports =
    List.map
      (fun (block : block) ->
        let is_reachable = Hashtbl.mem reachable block.label in
        let succ = successors block.terminator in
        let predecessors =
          List.filter_map
            (fun (candidate : block) ->
              if List.mem block.label (successors candidate.terminator)
              then Some candidate.label else None)
            func.blocks
        in
        let use, def = Hashtbl.find uses_defs block.label in
        let live_in, live_out, instruction_liveness =
          if not is_reachable then (None, None, None)
          else begin
            let input = Hashtbl.find live_ins block.label in
            let output = Hashtbl.find live_outs block.label in
            let initial = VarSet.union output (terminator_vars block.terminator) in
            let indexed = List.mapi (fun index instruction -> (index, instruction)) block.instructions in
            let _, states, dead =
              List.fold_left
                (fun (after, states, dead) (index, instruction) ->
                  let before = transfer instruction after in
                  let dead =
                    match instruction with
                    | Assign (name, _) when not (VarSet.mem name after) -> index :: dead
                    | _ -> dead
                  in
                  (before, { index; live_before = before; live_after = after } :: states, dead))
                (initial, [], []) (List.rev indexed)
            in
            List.iter (fun index -> dead_rev := (block.label, index) :: !dead_rev) dead;
            (Some input, Some output, Some states)
          end
        in
        { label = block.label; reachable = is_reachable; predecessors; successors = succ;
          use; def; live_in; live_out; instruction_liveness })
      func.blocks
  in
  { blocks = reports; dead_assignments = List.rev !dead_rev }
