type binop = Add | Sub | Mul

type expr =
  | Const of int
  | Var of string
  | Binop of binop * expr * expr

type instruction = Assign of string * expr | Eval of expr

type block = {
  id : string;
  instructions : instruction list;
  successors : string list;
}

type program = {
  entry : string;
  parameters : string list;
  blocks : block list;
}

type definition = Parameter of string | Assignment of string * int

type block_result = {
  block : string;
  incoming : definition list;
  outgoing : definition list;
}

type use = {
  block : string;
  instruction : int;
  path : string list;
  variable : string;
  definitions : definition list;
}

type report = { blocks : block_result list; uses : use list }

module StringMap = Map.Make (String)
module StringSet = Set.Make (String)
module DefSet = Set.Make (struct
  type t = definition
  let compare = compare
end)

let analyze (program : program) : report =
  let blocks =
    List.fold_left
      (fun map (b : block) ->
        if StringMap.mem b.id map then invalid_arg ("duplicate block: " ^ b.id);
        StringMap.add b.id b map)
      StringMap.empty program.blocks
  in
  if not (StringMap.mem program.entry blocks) then invalid_arg "missing entry block";
  StringMap.iter
    (fun _ (b : block) ->
      List.iter
        (fun id -> if not (StringMap.mem id blocks) then invalid_arg ("missing successor: " ^ id))
        b.successors)
    blocks;
  let params =
    List.fold_left
      (fun seen p ->
        if StringSet.mem p seen then invalid_arg ("duplicate parameter: " ^ p);
        StringSet.add p seen)
      StringSet.empty program.parameters
  in
  let rec visit seen = function
    | [] -> seen
    | id :: rest when StringSet.mem id seen -> visit seen rest
    | id :: rest ->
        let b = StringMap.find id blocks in
        visit (StringSet.add id seen) (List.rev_append b.successors rest)
  in
  let reachable = visit StringSet.empty [program.entry] in
  let ids = StringSet.elements reachable in
  let variable_of = function
    | Parameter p -> p
    | Assignment (id, index) ->
        let b = StringMap.find id blocks in
        match List.nth b.instructions index with
        | Assign (v, _) -> v
        | Eval _ -> assert false
  in
  let replace variable definition state =
    DefSet.add definition (DefSet.filter (fun d -> variable_of d <> variable) state)
  in
  let transfer (b : block) state =
    List.fold_left
      (fun (index, state) instruction ->
        let state = match instruction with
          | Assign (v, _) -> replace v (Assignment (b.id, index)) state
          | Eval _ -> state
        in
        (index + 1, state))
      (0, state) b.instructions
    |> snd
  in
  let initial = StringSet.fold (fun p s -> DefSet.add (Parameter p) s) params DefSet.empty in
  let predecessors =
    List.fold_left
      (fun map id ->
        let b = StringMap.find id blocks in
        List.fold_left
          (fun map successor ->
            let old = match StringMap.find_opt successor map with Some x -> x | None -> [] in
            StringMap.add successor (id :: old) map)
          map b.successors)
      StringMap.empty ids
  in
  let empty_states = List.fold_left (fun m id -> StringMap.add id DefSet.empty m) StringMap.empty ids in
  let incoming = ref empty_states and outgoing = ref empty_states in
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter
      (fun id ->
        let preds = match StringMap.find_opt id predecessors with Some p -> p | None -> [] in
        let seed = if id = program.entry then initial else DefSet.empty in
        let input = List.fold_left (fun s pred -> DefSet.union s (StringMap.find pred !outgoing)) seed preds in
        let output = transfer (StringMap.find id blocks) input in
        if not (DefSet.equal input (StringMap.find id !incoming)) ||
           not (DefSet.equal output (StringMap.find id !outgoing)) then changed := true;
        incoming := StringMap.add id input !incoming;
        outgoing := StringMap.add id output !outgoing)
      ids
  done;
  let results = List.map (fun id ->
    { block = id; incoming = DefSet.elements (StringMap.find id !incoming);
      outgoing = DefSet.elements (StringMap.find id !outgoing) }) ids in
  let uses = ref [] in
  List.iter
    (fun id ->
      let b = StringMap.find id blocks in
      let state = ref (StringMap.find id !incoming) in
      List.iteri
        (fun index instruction ->
          let rec read path = function
            | Const _ -> ()
            | Var variable ->
                let definitions = DefSet.elements (DefSet.filter (fun d -> variable_of d = variable) !state) in
                uses := { block = id; instruction = index; path = List.rev path; variable; definitions } :: !uses
            | Binop (_, left, right) -> read ("left" :: path) left; read ("right" :: path) right
          in
          match instruction with
          | Eval expr -> read [] expr
          | Assign (variable, expr) ->
              read [] expr;
              state := replace variable (Assignment (id, index)) !state)
        b.instructions)
    ids;
  { blocks = results; uses = List.rev !uses }
