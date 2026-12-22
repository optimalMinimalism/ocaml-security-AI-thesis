module VarSet = Set.Make (String)

type operator = Add | Sub | Mul

type expr =
  | Const of int
  | Var of string
  | Binop of operator * expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  label : string;
  instructions : instruction list;
  terminator : terminator;
}

type func = {
  entry : string;
  blocks : block list;
}

type instruction_liveness = {
  index : int;
  before : VarSet.t;
  after : VarSet.t;
}

type block_liveness = {
  live_in : VarSet.t;
  live_out : VarSet.t;
  instruction_liveness : instruction_liveness list;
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
  destination : string;
}

type report = {
  blocks : block_report list;
  dead_assignments : dead_assignment list;
}

let rec variables = function
  | Const _ -> VarSet.empty
  | Var name -> VarSet.singleton name
  | Binop (_, left, right) ->
      VarSet.union (variables left) (variables right)

let terminator_variables = function
  | Jump _ | Return None -> VarSet.empty
  | Branch (condition, _, _) | Return (Some condition) -> variables condition

let successor_names = function
  | Jump label -> [label]
  | Branch (_, yes, no) -> if yes = no then [yes] else [yes; no]
  | Return _ -> []

let block_use_def (block : block) =
  let use = ref VarSet.empty in
  let def = ref VarSet.empty in
  let add_uses vars =
    use := VarSet.union !use (VarSet.diff vars !def)
  in
  List.iter
    (function
      | Assign (destination, expression) ->
          (* L'espressione viene letta prima della definizione. *)
          add_uses (variables expression);
          def := VarSet.add destination !def
      | Print expression -> add_uses (variables expression))
    block.instructions;
  add_uses (terminator_variables block.terminator);
  (!use, !def)

let instruction_transfer instruction after =
  match instruction with
  | Assign (destination, expression) ->
      VarSet.union (variables expression) (VarSet.remove destination after)
  | Print expression -> VarSet.union (variables expression) after

let analyze (func : func) : report =
  let blocks = Array.of_list func.blocks in
  let count = Array.length blocks in
  let indices = Hashtbl.create count in
  Array.iteri
    (fun index (block : block) ->
      if Hashtbl.mem indices block.label then
        invalid_arg ("Liveness.analyze: duplicate block " ^ block.label);
      Hashtbl.add indices block.label index)
    blocks;
  let find label =
    match Hashtbl.find_opt indices label with
    | Some index -> index
    | None -> invalid_arg ("Liveness.analyze: unknown block " ^ label)
  in
  let entry = find func.entry in
  let successors =
    Array.map
      (fun (block : block) ->
        List.map find (successor_names block.terminator))
      blocks
  in
  let predecessors = Array.make count [] in
  Array.iteri
    (fun source targets ->
      List.iter
        (fun target ->
          predecessors.(target) <- source :: predecessors.(target))
        targets)
    successors;
  Array.iteri
    (fun index sources -> predecessors.(index) <- List.rev sources)
    predecessors;
  let reachable = Array.make count false in
  let pending = Stack.create () in
  reachable.(entry) <- true;
  Stack.push entry pending;
  while not (Stack.is_empty pending) do
    let source = Stack.pop pending in
    List.iter
      (fun target ->
        if not reachable.(target) then begin
          reachable.(target) <- true;
          Stack.push target pending
        end)
      successors.(source)
  done;
  let use_def = Array.map block_use_def blocks in
  let live_in = Array.make count VarSet.empty in
  let live_out = Array.make count VarSet.empty in
  let changed = ref true in
  while !changed do
    changed := false;
    for index = count - 1 downto 0 do
      if reachable.(index) then begin
        let outgoing =
          List.fold_left
            (fun acc target -> VarSet.union acc live_in.(target))
            VarSet.empty successors.(index)
        in
        let use, def = use_def.(index) in
        let incoming = VarSet.union use (VarSet.diff outgoing def) in
        if not (VarSet.equal outgoing live_out.(index))
           || not (VarSet.equal incoming live_in.(index)) then begin
          live_out.(index) <- outgoing;
          live_in.(index) <- incoming;
          changed := true
        end
      end
    done
  done;
  let dead_assignments = ref [] in
  let reports =
    Array.mapi
      (fun block_index (block : block) ->
        let liveness =
          if not reachable.(block_index) then None
          else begin
            let instructions = Array.of_list block.instructions in
            (* LIVE_OUT esclude gli usi del terminatore, che vanno
               aggiunti prima di attraversare le istruzioni a ritroso. *)
            let current =
              ref (VarSet.union live_out.(block_index)
                     (terminator_variables block.terminator))
            in
            let details = ref [] in
            let block_dead = ref [] in
            for index = Array.length instructions - 1 downto 0 do
              let instruction = instructions.(index) in
              let after = !current in
              let before = instruction_transfer instruction after in
              details := { index; before; after } :: !details;
              (match instruction with
               | Assign (destination, _) when not (VarSet.mem destination after) ->
                   block_dead :=
                     { block = block.label; index; destination } :: !block_dead
               | Assign _ | Print _ -> ());
              current := before
            done;
            (* Accumulo globale inverso, invertito una sola volta alla fine. *)
            List.iter
              (fun assignment ->
                dead_assignments := assignment :: !dead_assignments)
              !block_dead;
            Some {
              live_in = live_in.(block_index);
              live_out = live_out.(block_index);
              instruction_liveness = !details;
            }
          end
        in
        let use, def = use_def.(block_index) in
        let labels ids = List.map (fun id -> blocks.(id).label) ids in
        {
          name = block.label;
          reachable = reachable.(block_index);
          predecessors = labels predecessors.(block_index);
          successors = labels successors.(block_index);
          use;
          def;
          liveness;
        })
      blocks
  in
  {
    blocks = Array.to_list reports;
    dead_assignments = List.rev !dead_assignments;
  }
