type operand = Lit of int | Var of string
type expr = Operand of operand | Add of operand * operand | Sub of operand * operand
type instruction = Assign of string * expr
type terminator = Return of operand | Jump of string | Branch_eq of operand * operand * string * string
type block = { id : string; instructions : instruction list; terminator : terminator }
type program = { entry : string; variables : string list; blocks : block list }

type value = Unknown | Constant of int
type state = Unreachable | Reachable of (string * value) list
type block_state = { id : string; input : state; output : state }
type result = { states : block_state list; unreachable : string list; simplified : program }

module S = Set.Make (String)
module M = Map.Make (String)

type env = value M.t

let vars_operand acc = function Lit _ -> acc | Var x -> S.add x acc
let vars_expr acc = function
  | Operand a -> vars_operand acc a
  | Add (a, b) | Sub (a, b) -> vars_operand (vars_operand acc a) b
let vars_block acc b =
  let acc = List.fold_left (fun s (Assign (x, e)) -> vars_expr (S.add x s) e) acc b.instructions in
  match b.terminator with
  | Return a -> vars_operand acc a
  | Jump _ -> acc
  | Branch_eq (a, b, _, _) -> vars_operand (vars_operand acc a) b

let value env = function Lit n -> Constant n | Var x -> M.find x env
let eval env = function
  | Operand a -> value env a
  | Add (a, b) -> (match value env a, value env b with Constant x, Constant y -> Constant (x + y) | _ -> Unknown)
  | Sub (a, b) -> (match value env a, value env b with Constant x, Constant y -> Constant (x - y) | _ -> Unknown)
let transfer env (Assign (x, e)) = M.add x (eval env e) env
let join a b = M.merge (fun _ x y -> match x, y with
  | Some (Constant x), Some (Constant y) when x = y -> Some (Constant x)
  | Some _, Some _ -> Some Unknown
  | _ -> invalid_arg "inconsistent environments") a b
let successors env = function
  | Return _ -> []
  | Jump dst -> [dst]
  | Branch_eq (a, b, yes, no) ->
      match value env a, value env b with
      | Constant x, Constant y -> [if x = y then yes else no]
      | _ -> [yes; no]
let rewrite_operand env op = match value env op with Constant n -> Lit n | Unknown -> op
let rewrite_expr env e =
  match eval env e with
  | Constant n -> Operand (Lit n)
  | Unknown -> match e with
    | Operand a -> Operand (rewrite_operand env a)
    | Add (a, b) -> Add (rewrite_operand env a, rewrite_operand env b)
    | Sub (a, b) -> Sub (rewrite_operand env a, rewrite_operand env b)
let rewrite_term env = function
  | Return a -> Return (rewrite_operand env a)
  | Jump dst -> Jump dst
  | Branch_eq (a, b, yes, no) ->
      match value env a, value env b with
      | Constant x, Constant y -> Jump (if x = y then yes else no)
      | _ -> Branch_eq (rewrite_operand env a, rewrite_operand env b, yes, no)

let analyze p =
  let variables = List.fold_left (fun s x -> S.add x s) S.empty p.variables in
  let variables = List.fold_left vars_block variables p.blocks in
  let initial = S.fold (fun x env -> M.add x Unknown env) variables M.empty in
  let blocks = List.fold_left (fun m b -> M.add b.id b m) M.empty p.blocks in
  if not (M.mem p.entry blocks) then invalid_arg "entry block does not exist";
  let inputs = ref (M.singleton p.entry initial) in
  let outputs = ref M.empty in
  let queue = Queue.create () in
  Queue.add p.entry queue;
  while not (Queue.is_empty queue) do
    let id = Queue.take queue in
    let b = M.find id blocks in
    let env = M.find id !inputs in
    let out = List.fold_left transfer env b.instructions in
    outputs := M.add id out !outputs;
    List.iter (fun dst ->
      let previous = M.find_opt dst !inputs in
      let next = match previous with None -> out | Some old -> join old out in
      if previous <> Some next then begin
        inputs := M.add dst next !inputs;
        Queue.add dst queue
      end) (successors out b.terminator)
  done;
  let public map id = match M.find_opt id map with None -> Unreachable | Some env -> Reachable (M.bindings env) in
  let states = List.map (fun b -> { id = b.id; input = public !inputs b.id; output = public !outputs b.id }) p.blocks in
  let unreachable = List.filter_map (fun b -> if M.mem b.id !inputs then None else Some b.id) p.blocks in
  let simplified_blocks = List.filter_map (fun b ->
    match M.find_opt b.id !inputs with
    | None -> None
    | Some input ->
        let env, rev = List.fold_left (fun (env, acc) ((Assign (x, e)) as instr) ->
          let rewritten = Assign (x, rewrite_expr env e) in
          (transfer env instr, rewritten :: acc)) (input, []) b.instructions in
        Some { b with instructions = List.rev rev; terminator = rewrite_term env b.terminator }) p.blocks in
  { states; unreachable; simplified = { p with blocks = simplified_blocks } }
