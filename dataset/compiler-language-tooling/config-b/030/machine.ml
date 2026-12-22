type expr = Int of int | Var of string | Add of expr * expr
          | Sub of expr * expr | Mul of expr * expr
          | Eq of expr * expr | Lt of expr * expr
type instruction = Set of string * expr | Jump of int
                 | Branch of expr * int * int
                 | Call of string * string * expr list
                 | Return of expr | Emit of expr
type func = { name : string; params : string list; body : instruction array }
type program = func list
type location = { function_name : string; index : int }
type diagnostic = { position : location option; message : string }
type status = Ready | Suspended | Terminated of int | Error of diagnostic
type frame = {
  id : int; function_name : string; pc : int;
  locals : (string * int) list; return_to : string option;
}
type t = {
  program : program; stack : frame list; emitted : int list;
  state : status; next_id : int;
}
exception Fault of string
let fail message = raise (Fault message)
let frames t = t.stack
let output t = List.rev t.emitted
let status t = t.state
let location t = match t.stack with
  | [] -> None
  | f :: _ -> Some { function_name = f.function_name; index = f.pc }
let find_function program name =
  match List.find_opt (fun f -> f.name = name) program with
  | Some f -> f | None -> fail ("unknown function: " ^ name)
let bindings params args =
  if List.length params <> List.length args then fail "arity mismatch";
  List.combine params args
let create program entry args =
  let program = List.map (fun f -> { f with body = Array.copy f.body }) program in
  let base = { program; stack = []; emitted = []; state = Ready; next_id = 1 } in
  try
    let names = List.map (fun f -> f.name) program in
    if List.length names <> List.length (List.sort_uniq String.compare names)
    then fail "duplicate function";
    List.iter (fun f ->
      if List.length f.params <> List.length (List.sort_uniq String.compare f.params)
      then fail ("duplicate parameter: " ^ f.name)) program;
    let fn = find_function program entry in
    let locals = bindings fn.params args in
    { base with stack = [{ id = 0; function_name = entry; pc = 0;
                           locals; return_to = None }] }
  with Fault message ->
    { base with state = Error {
        position = Some { function_name = entry; index = 0 }; message } }
let rec evaluate f = function
  | Int n -> n
  | Var x -> (match List.assoc_opt x f.locals with
      | Some n -> n | None -> fail ("unknown variable: " ^ x))
  | Add (a,b) -> binary f ( + ) a b
  | Sub (a,b) -> binary f ( - ) a b
  | Mul (a,b) -> binary f ( * ) a b
  | Eq (a,b) -> binary f (fun x y -> if x = y then 1 else 0) a b
  | Lt (a,b) -> binary f (fun x y -> if x < y then 1 else 0) a b
and binary f op a b =
  let x = evaluate f a in
  let y = evaluate f b in op x y
let eval f e = try Ok (evaluate f e) with Fault s -> Error s
let instruction t = match t.stack with
  | [] -> fail "empty stack"
  | f :: _ ->
      let fn = find_function t.program f.function_name in
      if f.pc < 0 || f.pc >= Array.length fn.body then
        fail ("instruction index out of bounds: " ^ string_of_int f.pc);
      fn.body.(f.pc)
let current_instruction t = try Ok (instruction t) with Fault s -> Error s
let bind locals name value =
  List.sort (fun (a,_) (b,_) -> String.compare a b)
    ((name,value) :: List.remove_assoc name locals)
let step t = match t.state with
  | Terminated _ | Error _ -> t
  | Ready | Suspended ->
    try
      let ins = instruction t in
      match t.stack with
      | [] -> assert false
      | f :: rest ->
        let replace f = { t with stack = f :: rest; state = Ready } in
        let advance f = replace { f with pc = f.pc + 1 } in
        match ins with
        | Set (x,e) -> advance { f with locals = bind f.locals x (evaluate f e) }
        | Jump pc -> replace { f with pc }
        | Branch (e,yes,no) ->
            replace { f with pc = if evaluate f e <> 0 then yes else no }
        | Emit e ->
            let n = evaluate f e in
            { (advance f) with emitted = n :: t.emitted }
        | Call (destination,name,args) ->
            let values = List.map (evaluate f) args in
            let fn = find_function t.program name in
            let locals = bindings fn.params values in
            let callee = { id = t.next_id; function_name = name; pc = 0;
                           locals; return_to = Some destination } in
            { t with stack = callee :: { f with pc = f.pc + 1 } :: rest;
                     state = Ready; next_id = t.next_id + 1 }
        | Return e ->
            let value = evaluate f e in
            (match rest with
             | [] -> { t with stack = []; state = Terminated value }
             | caller :: tail ->
                 let destination = match f.return_to with
                   | Some x -> x | None -> fail "missing return destination" in
                 let caller = { caller with locals = bind caller.locals destination value } in
                 { t with stack = caller :: tail; state = Ready })
    with Fault message ->
      { t with state = Error { position = location t; message } }
let suspend t = match t.state with
  | Ready | Suspended -> { t with state = Suspended }
  | _ -> t
let set_local t id name value =
  match t.state with
  | Ready | Terminated _ | Error _ -> Result.Error "machine is not suspended"
  | Suspended ->
      match List.find_opt (fun f -> f.id = id) t.stack with
      | None -> Result.Error "unknown frame"
      | Some f when not (List.mem_assoc name f.locals) ->
          Result.Error ("unknown variable: " ^ name)
      | Some _ -> Ok { t with stack = List.map (fun f ->
          if f.id = id then { f with locals = bind f.locals name value } else f) t.stack }
