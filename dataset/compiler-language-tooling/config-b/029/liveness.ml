module VarSet = Set.Make (String)

type binop = Add | Sub | Mul

type expr =
  | Const of int
  | Var of string
  | Binop of binop * expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  name : string;
  instructions : instruction list;
  terminator : terminator;
}

type func = {
  entry : string;
  blocks : block list;
}

type instruction_liveness = {
  index : int;
  live_before : VarSet.t;
  live_after : VarSet.t;
}

type block_liveness = {
  live_in : VarSet.t;
  live_out : VarSet.t;
  instructions : instruction_liveness list;
}

type block_report = {
  name : string;
  reachable : bool;
  predecessors : string list;
  successors : string list;
  use : VarSet.t;
  def : VarSet.t;
  liveness : block_liveness option;
}

type dead_assignment = {
  block : string;
  index : int;
}

type report = {
  blocks : block_report list;
  dead_assignments : dead_assignment list;
}

let rec expr_vars = function
  | Const _ -> VarSet.empty
  | Var name -> VarSet.singleton name
  | Binop (_, left, right) ->
      VarSet.union (expr_vars left) (expr_vars right)

let terminator_vars = function
  | Jump _ | Return None -> VarSet.empty
  | Branch (expr, _, _) | Return (Some expr) -> expr_vars expr

let successors_of = function
  | Jump name -> [name]
  | Branch (_, yes, no) -> if yes = no then [yes] else [yes; no]
  | Return _ -> []

let use_def (b : block) =
  let use, def =
    List.fold_left
      (fun (use, def) instruction ->
        let expr, destination =
          match instruction with
          | Assign (name, expr) -> expr, Some name
          | Print expr -> expr, None
        in
        (* Read the expression before defining the destination. *)
        let use = VarSet.union use (VarSet.diff (expr_vars expr) def) in
        let def =
          match destination with
          | None -> def
          | Some name -> VarSet.add name def
        in
        use, def)
      (VarSet.empty, VarSet.empty) b.instructions
  in
  VarSet.union use (VarSet.diff (terminator_vars b.terminator) def), def

let transfer_instruction instruction after =
  match instruction with
  | Print expr -> VarSet.union (expr_vars expr) after
  | Assign (name, expr) ->
      VarSet.union (expr_vars expr) (VarSet.remove name after)

let analyze (fn : func) : report =
  let count = List.length fn.blocks in
  let by_name : (string, block) Hashtbl.t = Hashtbl.create count in
  List.iter
    (fun (b : block) ->
      if Hashtbl.mem by_name b.name then
        invalid_arg ("Liveness.analyze: duplicate block " ^ b.name);
      Hashtbl.add by_name b.name b)
    fn.blocks;
  if not (Hashtbl.mem by_name fn.entry) then
    invalid_arg ("Liveness.analyze: unknown entry " ^ fn.entry);
  let successors = Hashtbl.create count in
  let predecessors = Hashtbl.create count in
  List.iter
    (fun (b : block) -> Hashtbl.add predecessors b.name [])
    fn.blocks;
  List.iter
    (fun (b : block) ->
      let targets = successors_of b.terminator in
      Hashtbl.add successors b.name targets;
      List.iter
        (fun target ->
          if not (Hashtbl.mem by_name target) then
            invalid_arg ("Liveness.analyze: unknown target " ^ target);
          Hashtbl.replace predecessors target
            (b.name :: Hashtbl.find predecessors target))
        targets)
    fn.blocks;
  (* Restore input order for predecessors, including unreachable sources. *)
  List.iter
    (fun (b : block) ->
      Hashtbl.replace predecessors b.name
        (List.rev (Hashtbl.find predecessors b.name)))
    fn.blocks;
  let reachable = Hashtbl.create count in
  let work = Queue.create () in
  Hashtbl.add reachable fn.entry ();
  Queue.add fn.entry work;
  while not (Queue.is_empty work) do
    let name = Queue.take work in
    List.iter
      (fun target ->
        if not (Hashtbl.mem reachable target) then begin
          Hashtbl.add reachable target ();
          Queue.add target work
        end)
      (Hashtbl.find successors name)
  done;
  let summaries = Hashtbl.create count in
  let ins = Hashtbl.create count in
  let outs = Hashtbl.create count in
  List.iter
    (fun (b : block) ->
      Hashtbl.add summaries b.name (use_def b);
      if Hashtbl.mem reachable b.name then begin
        Hashtbl.add ins b.name VarSet.empty;
        Hashtbl.add outs b.name VarSet.empty
      end)
    fn.blocks;
  let reachable_blocks =
    List.filter (fun (b : block) -> Hashtbl.mem reachable b.name) fn.blocks
  in
  let reverse_blocks = List.rev reachable_blocks in
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter
      (fun (b : block) ->
        let live_out =
          List.fold_left
            (fun acc target -> VarSet.union acc (Hashtbl.find ins target))
            VarSet.empty (Hashtbl.find successors b.name)
        in
        let use, def = Hashtbl.find summaries b.name in
        let live_in = VarSet.union use (VarSet.diff live_out def) in
        if not (VarSet.equal live_out (Hashtbl.find outs b.name))
           || not (VarSet.equal live_in (Hashtbl.find ins b.name)) then
          changed := true;
        Hashtbl.replace outs b.name live_out;
        Hashtbl.replace ins b.name live_in)
      reverse_blocks
  done;
  let dead_reversed = ref [] in
  let blocks =
    List.map
      (fun (b : block) ->
        let use, def = Hashtbl.find summaries b.name in
        let is_reachable = Hashtbl.mem reachable b.name in
        let liveness =
          if not is_reachable then None
          else
            let live_out = Hashtbl.find outs b.name in
            (* The terminator is after all ordinary instructions. *)
            let before_terminator =
              VarSet.union (terminator_vars b.terminator) live_out
            in
            let indexed = List.mapi (fun index instr -> index, instr) b.instructions in
            let _, instruction_reports =
              List.fold_left
                (fun (after, reports) (index, instr) ->
                  let before = transfer_instruction instr after in
                  let item = { index; live_before = before; live_after = after } in
                  before, item :: reports)
                (before_terminator, []) (List.rev indexed)
            in
            List.iter2
              (fun instr (item : instruction_liveness) ->
                match instr with
                | Assign (name, _) when not (VarSet.mem name item.live_after) ->
                    dead_reversed :=
                      { block = b.name; index = item.index } :: !dead_reversed
                | Assign _ | Print _ -> ())
              b.instructions instruction_reports;
            Some {
              live_in = Hashtbl.find ins b.name;
              live_out;
              instructions = instruction_reports;
            }
        in
        { name = b.name;
          reachable = is_reachable;
          predecessors = Hashtbl.find predecessors b.name;
          successors = Hashtbl.find successors b.name;
          use; def; liveness })
      fn.blocks
  in
  { blocks; dead_assignments = List.rev !dead_reversed }

let pp_names fmt names =
  Format.fprintf fmt "{%s}" (String.concat ", " names)

let pp_vars fmt vars = pp_names fmt (VarSet.elements vars)

let pp_report fmt (report : report) =
  List.iter
    (fun (b : block_report) ->
      Format.fprintf fmt
        "Blocco %s: raggiungibile=%b\n  predecessori=%a successori=%a\n  USE=%a DEF=%a\n"
        b.name b.reachable pp_names b.predecessors pp_names b.successors
        pp_vars b.use pp_vars b.def;
      match b.liveness with
      | None ->
          Format.fprintf fmt "  LIVE_IN=assente LIVE_OUT=assente\n"
      | Some live ->
          Format.fprintf fmt "  LIVE_IN=%a LIVE_OUT=%a\n"
            pp_vars live.live_in pp_vars live.live_out;
          List.iter
            (fun (item : instruction_liveness) ->
              Format.fprintf fmt "  istruzione %d: prima=%a dopo=%a\n"
                item.index pp_vars item.live_before pp_vars item.live_after)
            live.instructions)
    report.blocks;
  Format.fprintf fmt "Assegnazioni con risultato non vivo:\n";
  match report.dead_assignments with
  | [] -> Format.fprintf fmt "  nessuna\n"
  | assignments ->
      List.iter
        (fun (assignment : dead_assignment) ->
          Format.fprintf fmt "  %s:%d\n" assignment.block assignment.index)
        assignments
