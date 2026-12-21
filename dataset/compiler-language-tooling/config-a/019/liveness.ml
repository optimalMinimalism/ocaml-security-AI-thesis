module VarSet = Set.Make (String)
module LabelSet = Set.Make (String)

type binop = Add | Sub | Mul
type expr = Const of int | Var of string | Binop of binop * expr * expr
type instr = Assign of string * expr | Print of expr
type terminator = Jump of string | Branch of expr * string * string | Return of expr option
type block = { label : string; instructions : instr list; terminator : terminator }
type func = { entry : string; blocks : block list }
type instruction_liveness = { before : VarSet.t; after : VarSet.t }
type block_report = {
  label : string;
  reachable : bool;
  predecessors : string list;
  successors : string list;
  use : VarSet.t;
  def : VarSet.t;
  live_in : VarSet.t option;
  live_out : VarSet.t option;
  instructions : instruction_liveness list option;
}
type report = { blocks : block_report list; dead_assignments : (string * int) list }

let rec vars = function
  | Const _ -> VarSet.empty
  | Var x -> VarSet.singleton x
  | Binop (_, a, b) -> VarSet.union (vars a) (vars b)

let terminator_vars = function
  | Jump _ | Return None -> VarSet.empty
  | Branch (e, _, _) | Return (Some e) -> vars e

let successors = function
  | Jump dst -> [dst]
  | Branch (_, a, b) -> if a = b then [a] else [a; b]
  | Return _ -> []

let use_def block =
  let use, def = List.fold_left (fun (use, def) instr ->
    match instr with
    | Print e -> (VarSet.union use (VarSet.diff (vars e) def), def)
    | Assign (x, e) ->
        (VarSet.union use (VarSet.diff (vars e) def), VarSet.add x def)
  ) (VarSet.empty, VarSet.empty) block.instructions in
  (VarSet.union use (VarSet.diff (terminator_vars block.terminator) def), def)

let analyze (fn : func) =
  let table = Hashtbl.create (List.length fn.blocks) in
  List.iter (fun (b : block) ->
    if Hashtbl.mem table b.label then invalid_arg ("duplicate block: " ^ b.label);
    Hashtbl.add table b.label b
  ) fn.blocks;
  if not (Hashtbl.mem table fn.entry) then invalid_arg ("missing entry: " ^ fn.entry);
  List.iter (fun (b : block) ->
    List.iter (fun dst -> if not (Hashtbl.mem table dst) then invalid_arg ("missing destination: " ^ dst))
      (successors b.terminator)
  ) fn.blocks;
  let rec visit seen = function
    | [] -> seen
    | label :: rest when LabelSet.mem label seen -> visit seen rest
    | label :: rest ->
        let b = Hashtbl.find table label in
        visit (LabelSet.add label seen) (successors b.terminator @ rest)
  in
  let reachable = visit LabelSet.empty [fn.entry] in
  let facts = Hashtbl.create (List.length fn.blocks) in
  let ins = Hashtbl.create (List.length fn.blocks) in
  let outs = Hashtbl.create (List.length fn.blocks) in
  List.iter (fun (b : block) ->
    Hashtbl.add facts b.label (use_def b);
    Hashtbl.add ins b.label VarSet.empty;
    Hashtbl.add outs b.label VarSet.empty
  ) fn.blocks;
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter (fun (b : block) ->
      if LabelSet.mem b.label reachable then begin
        let out = List.fold_left (fun acc dst -> VarSet.union acc (Hashtbl.find ins dst))
          VarSet.empty (successors b.terminator) in
        let use, def = Hashtbl.find facts b.label in
        let incoming = VarSet.union use (VarSet.diff out def) in
        if not (VarSet.equal out (Hashtbl.find outs b.label)) ||
           not (VarSet.equal incoming (Hashtbl.find ins b.label)) then changed := true;
        Hashtbl.replace outs b.label out;
        Hashtbl.replace ins b.label incoming
      end
    ) (List.rev fn.blocks)
  done;
  let dead = ref [] in
  let reports = List.map (fun (b : block) ->
    let succ = successors b.terminator in
    let pred = List.filter_map (fun (other : block) ->
      if List.mem b.label (successors other.terminator) then Some other.label else None
    ) fn.blocks in
    let use, def = Hashtbl.find facts b.label in
    let is_reachable = LabelSet.mem b.label reachable in
    let live_in, live_out, instructions =
      if not is_reachable then (None, None, None)
      else
        let incoming = Hashtbl.find ins b.label and outgoing = Hashtbl.find outs b.label in
        let start = VarSet.union outgoing (terminator_vars b.terminator) in
        let indexed = List.mapi (fun i instr -> (i, instr)) b.instructions in
        let _, details = List.fold_left (fun (after, details) (i, instr) ->
          let before = match instr with
            | Print e -> VarSet.union (vars e) after
            | Assign (x, e) ->
                if not (VarSet.mem x after) then dead := (b.label, i) :: !dead;
                VarSet.union (vars e) (VarSet.remove x after)
          in
          (before, { before; after } :: details)
        ) (start, []) (List.rev indexed) in
        (Some incoming, Some outgoing, Some details)
    in
    { label = b.label; reachable = is_reachable; predecessors = pred; successors = succ;
      use; def; live_in; live_out; instructions }
  ) fn.blocks in
  let dead_set = Hashtbl.create (List.length !dead) in
  List.iter (fun key -> Hashtbl.replace dead_set key ()) !dead;
  let dead_assignments = List.concat_map (fun (b : block) ->
    List.filter_map (fun (i, _) ->
      if Hashtbl.mem dead_set (b.label, i) then Some (b.label, i) else None
    ) (List.mapi (fun i instr -> (i, instr)) b.instructions)
  ) fn.blocks in
  { blocks = reports; dead_assignments }
