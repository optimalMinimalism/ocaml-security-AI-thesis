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

type abstract_value = Unknown | Constant of int

type environment = abstract_value String_map.t

type state = Unreachable | Reachable of environment

type block_state = {
  block_id : string;
  in_state : state;
  out_state : state;
}

type result = {
  states : block_state list;
  unreachable_blocks : string list;
  simplified : program;
}

let invalid message = invalid_arg ("Constant_propagation: " ^ message)

let validate (p : program) =
  let variables = Hashtbl.create 16 in
  List.iter
    (fun name ->
      if Hashtbl.mem variables name then
        invalid ("variabile duplicata: " ^ name);
      Hashtbl.add variables name ())
    p.variables;
  let indices = Hashtbl.create 16 in
  List.iteri
    (fun i (b : block) ->
      if Hashtbl.mem indices b.id then
        invalid ("blocco duplicato: " ^ b.id);
      Hashtbl.add indices b.id i)
    p.blocks;
  let check_block name =
    if not (Hashtbl.mem indices name) then
      invalid ("blocco inesistente: " ^ name)
  in
  let check_variable name =
    if not (Hashtbl.mem variables name) then
      invalid ("variabile non dichiarata: " ^ name)
  in
  let check_operand = function
    | Lit _ -> ()
    | Var name -> check_variable name
  in
  let check_expr = function
    | Operand operand -> check_operand operand
    | Add (a, b) | Sub (a, b) ->
        check_operand a;
        check_operand b
  in
  check_block p.entry;
  List.iter
    (fun (b : block) ->
      List.iter
        (fun (Assign (name, expression)) ->
          check_variable name;
          check_expr expression)
        b.instructions;
      match b.terminator with
      | Return operand -> check_operand operand
      | Jump target -> check_block target
      | Branch_eq (a, b, yes, no) ->
          check_operand a;
          check_operand b;
          check_block yes;
          check_block no)
    p.blocks;
  indices

let equal_state a b =
  match a, b with
  | Unreachable, Unreachable -> true
  | Reachable a, Reachable b -> String_map.equal ( = ) a b
  | _ -> false

let join_value a b =
  match a, b with
  | Constant x, Constant y when x = y -> Constant x
  | _ -> Unknown

let join_state a b =
  match a, b with
  | Unreachable, state | state, Unreachable -> state
  | Reachable a, Reachable b ->
      Reachable (String_map.mapi
        (fun name value -> join_value value (String_map.find name b)) a)

let eval_operand env = function
  | Lit n -> Constant n
  | Var name -> String_map.find name env

let eval_expr env = function
  | Operand operand -> eval_operand env operand
  | Add (a, b) ->
      (match eval_operand env a, eval_operand env b with
       | Constant x, Constant y -> Constant (x + y)
       | _ -> Unknown)
  | Sub (a, b) ->
      (match eval_operand env a, eval_operand env b with
       | Constant x, Constant y -> Constant (x - y)
       | _ -> Unknown)

let transfer_instruction env (Assign (name, expression)) =
  String_map.add name (eval_expr env expression) env

let transfer instructions = function
  | Unreachable -> Unreachable
  | Reachable env ->
      Reachable (List.fold_left transfer_instruction env instructions)

let comparison env a b =
  match eval_operand env a, eval_operand env b with
  | Constant x, Constant y -> Some (x = y)
  | _ -> None

let successors env = function
  | Return _ -> []
  | Jump target -> [target]
  | Branch_eq (a, b, yes, no) ->
      (match comparison env a b with
       | Some true -> [yes]
       | Some false -> [no]
       | None -> if yes = no then [yes] else [yes; no])

let rewrite_operand env operand =
  match eval_operand env operand with
  | Constant n -> Lit n
  | Unknown -> operand

let rewrite_expr env expression =
  match eval_expr env expression with
  | Constant n -> Operand (Lit n)
  | Unknown ->
      match expression with
      | Operand operand -> Operand (rewrite_operand env operand)
      | Add (a, b) -> Add (rewrite_operand env a, rewrite_operand env b)
      | Sub (a, b) -> Sub (rewrite_operand env a, rewrite_operand env b)

let rewrite_terminator env = function
  | Return operand -> Return (rewrite_operand env operand)
  | Jump target -> Jump target
  | Branch_eq (a, b, yes, no) ->
      match comparison env a b with
      | Some true -> Jump yes
      | Some false -> Jump no
      | None ->
          Branch_eq (rewrite_operand env a, rewrite_operand env b, yes, no)

let rewrite_block (b : block) initial_env =
  let env, reversed =
    List.fold_left
      (fun (env, reversed) (Assign (name, expression) as instruction) ->
        let rewritten = Assign (name, rewrite_expr env expression) in
        let next_env = transfer_instruction env instruction in
        next_env, rewritten :: reversed)
      (initial_env, []) b.instructions
  in
  { b with
    instructions = List.rev reversed;
    terminator = rewrite_terminator env b.terminator }

let analyze (p : program) =
  let indices = validate p in
  let blocks = Array.of_list p.blocks in
  let count = Array.length blocks in
  let incoming = Array.make count Unreachable in
  let outgoing = Array.make count Unreachable in
  let queued = Array.make count false in
  let worklist = Queue.create () in
  let enqueue i =
    if not queued.(i) then begin
      queued.(i) <- true;
      Queue.add i worklist
    end
  in
  let initial_env =
    List.fold_left
      (fun env name -> String_map.add name Unknown env)
      String_map.empty p.variables
  in
  let entry_index = Hashtbl.find indices p.entry in
  incoming.(entry_index) <- Reachable initial_env;
  enqueue entry_index;
  (* Gli ingressi crescono soltanto: fondo -> costante -> sconosciuto.
     Quando un confronto perde precisione si aggiungono archi, senza
     rimuovere contributi gia' propagati. L'ingresso esterno del blocco
     entry rimane sempre incluso nel suo stato. *)
  while not (Queue.is_empty worklist) do
    let i = Queue.take worklist in
    queued.(i) <- false;
    let b = blocks.(i) in
    let next_out = transfer b.instructions incoming.(i) in
    if not (equal_state outgoing.(i) next_out) then begin
      outgoing.(i) <- next_out;
      match next_out with
      | Unreachable -> ()
      | Reachable env ->
          List.iter
            (fun target ->
              let j = Hashtbl.find indices target in
              let joined = join_state incoming.(j) next_out in
              if not (equal_state incoming.(j) joined) then begin
                incoming.(j) <- joined;
                enqueue j
              end)
            (successors env b.terminator)
    end
  done;
  let states =
    Array.to_list
      (Array.mapi
        (fun i (b : block) ->
          { block_id = b.id;
            in_state = incoming.(i);
            out_state = outgoing.(i) })
        blocks)
  in
  let unreachable_rev = ref [] in
  let simplified_rev = ref [] in
  Array.iteri
    (fun i (b : block) ->
      match incoming.(i) with
      | Unreachable -> unreachable_rev := b.id :: !unreachable_rev
      | Reachable env ->
          simplified_rev := rewrite_block b env :: !simplified_rev)
    blocks;
  { states;
    unreachable_blocks = List.rev !unreachable_rev;
    simplified = { p with blocks = List.rev !simplified_rev } }
