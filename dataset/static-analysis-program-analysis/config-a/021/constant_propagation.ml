module String_map = Map.Make (String)

type operand = Lit of int | Var of string

type expr =
  | Operand of operand
  | Add of operand * operand
  | Sub of operand * operand

type instruction = Assign of string * expr

type terminator =
  | Return of operand
  | Jump of string
  | Branch_eq of operand * operand * string * string

type block = {
  id : string;
  instructions : instruction list;
  terminator : terminator;
}

type program = {
  entry : string;
  variables : string list;
  blocks : block list;
}

type value = Constant of int | Unknown

type state =
  | Unreachable
  | Reachable of value String_map.t

type block_state = {
  block_id : string;
  input : state;
  output : state;
}

type result = {
  states : block_state list;
  unreachable : string list;
  simplified : program;
}

let lookup env name =
  match String_map.find_opt name env with
  | Some value -> value
  | None -> Unknown

let eval_operand env = function
  | Lit n -> Constant n
  | Var name -> lookup env name

let eval_binary operation env a b =
  match eval_operand env a, eval_operand env b with
  | Constant x, Constant y -> Constant (operation x y)
  | _ -> Unknown

let eval_expr env = function
  | Operand operand -> eval_operand env operand
  | Add (a, b) -> eval_binary ( + ) env a b
  | Sub (a, b) -> eval_binary ( - ) env a b

let transfer_instruction env (Assign (name, expression)) =
  String_map.add name (eval_expr env expression) env

let transfer instructions = function
  | Unreachable -> Unreachable
  | Reachable env ->
      Reachable (List.fold_left transfer_instruction env instructions)

let join_value a b =
  match a, b with
  | Constant x, Constant y when x = y -> Constant x
  | _ -> Unknown

let join a b =
  match a, b with
  | Unreachable, state | state, Unreachable -> state
  | Reachable left, Reachable right ->
      Reachable
        (String_map.merge
           (fun _ x y ->
             match x, y with
             | Some a, Some b -> Some (join_value a b)
             | None, None -> None
             | _ -> Some Unknown)
           left right)

let equal_state a b =
  match a, b with
  | Unreachable, Unreachable -> true
  | Reachable x, Reachable y -> String_map.equal ( = ) x y
  | _ -> false

let branch_decision env a b =
  match eval_operand env a, eval_operand env b with
  | Constant x, Constant y -> Some (x = y)
  | _ -> None

let successors env = function
  | Return _ -> []
  | Jump target -> [target]
  | Branch_eq (a, b, yes, no) ->
      match branch_decision env a b with
      | Some true -> [yes]
      | Some false -> [no]
      | None -> if yes = no then [yes] else [yes; no]

let rewrite_operand env operand =
  match eval_operand env operand with
  | Constant n -> Lit n
  | Unknown -> operand

let rewrite_expr env expression =
  match eval_expr env expression with
  | Constant n -> Operand (Lit n)
  | Unknown ->
      match expression with
      | Operand a -> Operand (rewrite_operand env a)
      | Add (a, b) -> Add (rewrite_operand env a, rewrite_operand env b)
      | Sub (a, b) -> Sub (rewrite_operand env a, rewrite_operand env b)

let rewrite_terminator env = function
  | Return operand -> Return (rewrite_operand env operand)
  | Jump target -> Jump target
  | Branch_eq (a, b, yes, no) ->
      match branch_decision env a b with
      | Some true -> Jump yes
      | Some false -> Jump no
      | None ->
          Branch_eq (rewrite_operand env a, rewrite_operand env b, yes, no)

let rewrite_block env block =
  let final_env, reversed =
    List.fold_left
      (fun (env, instructions) ((Assign (name, expression)) as instruction) ->
        let rewritten = Assign (name, rewrite_expr env expression) in
        let next_env = transfer_instruction env instruction in
        next_env, rewritten :: instructions)
      (env, []) block.instructions
  in
  { block with
    instructions = List.rev reversed;
    terminator = rewrite_terminator final_env block.terminator }

let analyze program =
  let size = List.length program.blocks in
  let blocks = Hashtbl.create size in
  let inputs = Hashtbl.create size in
  let outputs = Hashtbl.create size in
  List.iter
    (fun block ->
      Hashtbl.add blocks block.id block;
      Hashtbl.add inputs block.id Unreachable;
      Hashtbl.add outputs block.id Unreachable)
    program.blocks;
  let initial_env =
    List.fold_left
      (fun env name -> String_map.add name Unknown env)
      String_map.empty program.variables
  in
  Hashtbl.replace inputs program.entry (Reachable initial_env);
  let queue = Queue.create () in
  let pending = Hashtbl.create size in
  let enqueue id =
    if not (Hashtbl.mem pending id) then begin
      Hashtbl.add pending id ();
      Queue.add id queue
    end
  in
  enqueue program.entry;
  (* Gli ingressi crescono nel reticolo:
     Unreachable < Constant n < Unknown.
     Un arco scoperto resta valido: se una condizione perde precisione,
     vengono considerati entrambi i successori. I contributi precedenti
     sono quindi assorbiti dai contributi successivi, meno precisi. *)
  while not (Queue.is_empty queue) do
    let id = Queue.take queue in
    Hashtbl.remove pending id;
    let block = Hashtbl.find blocks id in
    let output = transfer block.instructions (Hashtbl.find inputs id) in
    Hashtbl.replace outputs id output;
    match output with
    | Unreachable -> ()
    | Reachable env ->
        List.iter
          (fun target ->
            let old_input = Hashtbl.find inputs target in
            let new_input = join old_input output in
            if not (equal_state old_input new_input) then begin
              Hashtbl.replace inputs target new_input;
              enqueue target
            end)
          (successors env block.terminator)
  done;
  let states =
    List.map
      (fun block ->
        { block_id = block.id;
          input = Hashtbl.find inputs block.id;
          output = Hashtbl.find outputs block.id })
      program.blocks
  in
  let unreachable =
    List.filter_map
      (fun block ->
        match Hashtbl.find inputs block.id with
        | Unreachable -> Some block.id
        | Reachable _ -> None)
      program.blocks
  in
  let simplified_blocks =
    List.filter_map
      (fun block ->
        match Hashtbl.find inputs block.id with
        | Unreachable -> None
        | Reachable env -> Some (rewrite_block env block))
      program.blocks
  in
  { states;
    unreachable;
    simplified = { program with blocks = simplified_blocks } }
