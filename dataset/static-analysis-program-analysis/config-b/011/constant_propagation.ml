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

type value = Unknown | Constant of int

type environment = (string * value) list

type state = Unreachable | Reachable of environment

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

let validate p =
  let vars = Hashtbl.create 16 in
  let blocks = Hashtbl.create 16 in
  let add_unique table what name =
    if Hashtbl.mem table name then invalid_arg ("duplicate " ^ what ^ ": " ^ name);
    Hashtbl.add table name ()
  in
  List.iter (add_unique vars "variable") p.variables;
  List.iter (fun b -> add_unique blocks "block" b.id) p.blocks;
  let check_block name =
    if not (Hashtbl.mem blocks name) then invalid_arg ("unknown block: " ^ name)
  in
  let check_var name =
    if not (Hashtbl.mem vars name) then invalid_arg ("unknown variable: " ^ name)
  in
  let check_operand = function Lit _ -> () | Var name -> check_var name in
  let check_expr = function
    | Operand x -> check_operand x
    | Add (x, y) | Sub (x, y) -> check_operand x; check_operand y
  in
  check_block p.entry;
  List.iter (fun b ->
    List.iter (fun (Assign (name, e)) -> check_var name; check_expr e) b.instructions;
    match b.terminator with
    | Return x -> check_operand x
    | Jump target -> check_block target
    | Branch_eq (x, y, yes, no) ->
        check_operand x; check_operand y; check_block yes; check_block no
  ) p.blocks

let lookup env name = List.assoc name env

let eval_operand env = function
  | Lit n -> Constant n
  | Var name -> lookup env name

let eval_expr env = function
  | Operand x -> eval_operand env x
  | Add (x, y) ->
      (match eval_operand env x, eval_operand env y with
       | Constant a, Constant b -> Constant (a + b)
       | _ -> Unknown)
  | Sub (x, y) ->
      (match eval_operand env x, eval_operand env y with
       | Constant a, Constant b -> Constant (a - b)
       | _ -> Unknown)

let assign env name value =
  List.map (fun (key, old) -> if key = name then (key, value) else (key, old)) env

let transfer env instructions =
  List.fold_left (fun current (Assign (name, e)) ->
    assign current name (eval_expr current e)
  ) env instructions

let join a b =
  match a, b with
  | Unreachable, x | x, Unreachable -> x
  | Reachable left, Reachable right ->
      Reachable (List.map2 (fun (name, x) (_, y) ->
        let v = match x, y with
          | Constant a, Constant b when a = b -> Constant a
          | _ -> Unknown
        in
        (name, v)
      ) left right)

let successors env = function
  | Return _ -> []
  | Jump target -> [target]
  | Branch_eq (x, y, yes, no) ->
      match eval_operand env x, eval_operand env y with
      | Constant a, Constant b -> [if a = b then yes else no]
      | _ -> if yes = no then [yes] else [yes; no]

let rewrite_operand env operand =
  match eval_operand env operand with
  | Constant n -> Lit n
  | Unknown -> operand

let rewrite_expr env expr =
  match eval_expr env expr with
  | Constant n -> Operand (Lit n)
  | Unknown ->
      match expr with
      | Operand x -> Operand (rewrite_operand env x)
      | Add (x, y) -> Add (rewrite_operand env x, rewrite_operand env y)
      | Sub (x, y) -> Sub (rewrite_operand env x, rewrite_operand env y)

let rewrite_block env block =
  let rec rewrite_instructions env acc = function
    | [] -> (List.rev acc, env)
    | Assign (name, expr) :: rest ->
        let rewritten = Assign (name, rewrite_expr env expr) in
        let next = assign env name (eval_expr env expr) in
        rewrite_instructions next (rewritten :: acc) rest
  in
  let instructions, final_env = rewrite_instructions env [] block.instructions in
  let terminator = match block.terminator with
    | Return x -> Return (rewrite_operand final_env x)
    | Jump target -> Jump target
    | Branch_eq (x, y, yes, no) ->
        match eval_operand final_env x, eval_operand final_env y with
        | Constant a, Constant b -> Jump (if a = b then yes else no)
        | _ -> Branch_eq (rewrite_operand final_env x, rewrite_operand final_env y, yes, no)
  in
  { block with instructions; terminator }

let analyze p =
  validate p;
  let inputs = Hashtbl.create (List.length p.blocks) in
  List.iter (fun b -> Hashtbl.add inputs b.id Unreachable) p.blocks;
  let initial = Reachable (List.map (fun name -> (name, Unknown)) p.variables) in
  Hashtbl.replace inputs p.entry initial;
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter (fun block ->
      match Hashtbl.find inputs block.id with
      | Unreachable -> ()
      | Reachable env ->
          let out = transfer env block.instructions in
          List.iter (fun target ->
            let old = Hashtbl.find inputs target in
            let next = join old (Reachable out) in
            if next <> old then begin
              Hashtbl.replace inputs target next;
              changed := true
            end
          ) (successors out block.terminator)
    ) p.blocks
  done;
  let states = List.map (fun block ->
    let input = Hashtbl.find inputs block.id in
    let output = match input with
      | Unreachable -> Unreachable
      | Reachable env -> Reachable (transfer env block.instructions)
    in
    { block_id = block.id; input; output }
  ) p.blocks in
  let unreachable = List.filter_map (fun block ->
    match Hashtbl.find inputs block.id with
    | Unreachable -> Some block.id
    | Reachable _ -> None
  ) p.blocks in
  let blocks = List.filter_map (fun block ->
    match Hashtbl.find inputs block.id with
    | Unreachable -> None
    | Reachable env -> Some (rewrite_block env block)
  ) p.blocks in
  { states; unreachable; simplified = { p with blocks } }
