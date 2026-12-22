type expr = Int of int | Var of string | Add of expr * expr
          | Sub of expr * expr | Mul of expr * expr
          | Eq of expr * expr | Lt of expr * expr
 type instruction = Set of string * expr | Jump of int
                  | Branch of expr * int * int
                  | Call of string * string * expr list
                  | Return of expr | Emit of expr
 type func = { name : string; params : string list; body : instruction array }
 type position = { function_name : string; index : int }
 type diagnostic = { position : position option; message : string }
 type status = Ready | Suspended | Terminated of int | Error of diagnostic
 type frame = { id : int; function_name : string; pc : int;
                locals : (string * int) list; destination : string option }
 type t = { functions : func list; stack : frame list; emitted : int list;
            state : status; next_id : int }
let frames t = t.stack
let output t = List.rev t.emitted
let status t = t.state
let position t = match t.stack with
  | [] -> None
  | f :: _ -> Some { function_name = f.function_name; index = f.pc }
let fail t message = { t with state = Error { position = position t; message } }
let find_function t name = List.find_opt (fun f -> f.name = name) t.functions
let unique xs = List.length xs = List.length (List.sort_uniq String.compare xs)
let create functions entry arguments =
  let functions = List.map (fun f -> { f with body = Array.copy f.body }) functions in
  let t = { functions; stack = []; emitted = []; state = Ready; next_id = 0 } in
  let initial_error message =
    { t with state = Error { position = Some { function_name = entry; index = 0 }; message } } in
  if not (unique (List.map (fun f -> f.name) functions)) then initial_error "duplicate function"
  else if List.exists (fun f -> not (unique f.params)) functions then initial_error "duplicate parameter"
  else match find_function t entry with
  | None -> initial_error ("unknown function: " ^ entry)
  | Some f when List.length f.params <> List.length arguments -> initial_error "wrong entry arity"
  | Some f -> { t with stack = [{ id = 0; function_name = entry; pc = 0;
      locals = List.combine f.params arguments; destination = None }]; next_id = 1 }
let rec eval f = function
  | Int n -> Ok n
  | Var x -> (match List.assoc_opt x f.locals with
      | Some n -> Ok n | None -> Error ("unknown variable: " ^ x))
  | Add (a,b) -> binary f ( + ) a b
  | Sub (a,b) -> binary f ( - ) a b
  | Mul (a,b) -> binary f ( * ) a b
  | Eq (a,b) -> binary f (fun x y -> if x = y then 1 else 0) a b
  | Lt (a,b) -> binary f (fun x y -> if x < y then 1 else 0) a b
and binary f op a b = match eval f a with
  | Error e -> Error e
  | Ok x -> match eval f b with Error e -> Error e | Ok y -> Ok (op x y)
let current_instruction t = match t.stack with
  | [] -> Error "empty stack"
  | f :: _ -> match find_function t f.function_name with
    | None -> Error ("unknown function: " ^ f.function_name)
    | Some fn -> if f.pc < 0 || f.pc >= Array.length fn.body then
        Error "instruction index out of bounds" else Ok fn.body.(f.pc)
let bind x v locals = (x,v) :: List.remove_assoc x locals
let suspend t = match t.state with Ready | Suspended -> { t with state = Suspended } | _ -> t
let step t = match t.state with
  | Terminated _ | Error _ -> t
  | Ready | Suspended ->
    match current_instruction t with
    | Error e -> fail t e
    | Ok instruction -> match t.stack with
      | [] -> fail t "empty stack"
      | f :: rest ->
        let replace f = { t with stack = f :: rest; state = Ready } in
        let advance f = replace { f with pc = f.pc + 1 } in
        let evaluated e k = match eval f e with Error e -> fail t e | Ok n -> k n in
        let jump pc = match find_function t f.function_name with
          | Some fn when pc >= 0 && pc < Array.length fn.body -> replace { f with pc }
          | _ -> fail t "jump target out of bounds" in
        match instruction with
        | Set (x,e) -> evaluated e (fun n -> advance { f with locals = bind x n f.locals })
        | Emit e -> evaluated e (fun n -> let t' = advance f in { t' with emitted = n :: t.emitted })
        | Jump pc -> jump pc
        | Branch (e,a,b) -> evaluated e (fun n -> jump (if n <> 0 then a else b))
        | Call (destination,name,args) ->
          let rec values = function
            | [] -> Ok []
            | e :: es -> match eval f e with
              | Error e -> Error e
              | Ok n -> match values es with Error e -> Error e | Ok ns -> Ok (n :: ns) in
          (match values args with
          | Error e -> fail t e
          | Ok ns -> match find_function t name with
            | None -> fail t ("unknown function: " ^ name)
            | Some fn when List.length fn.params <> List.length ns -> fail t "wrong call arity"
            | Some fn ->
              let child = { id = t.next_id; function_name = name; pc = 0;
                locals = List.combine fn.params ns; destination = Some destination } in
              { t with stack = child :: f :: rest; next_id = t.next_id + 1; state = Ready })
        | Return e -> evaluated e (fun n -> match rest with
            | [] -> { t with stack = []; state = Terminated n }
            | caller :: tail -> match f.destination with
              | None -> fail t "missing return destination"
              | Some x -> { t with stack = { caller with pc = caller.pc + 1;
                  locals = bind x n caller.locals } :: tail; state = Ready })
let set_local t id name value = match t.state with
  | Terminated _ | Error _ -> Error "machine is not suspended"
  | Ready | Suspended ->
    match List.find_opt (fun f -> f.id = id) t.stack with
    | None -> Error "unknown frame"
    | Some f when not (List.mem_assoc name f.locals) -> Error ("unknown variable: " ^ name)
    | Some _ -> Ok { t with stack = List.map (fun f -> if f.id = id then
        { f with locals = bind name value f.locals } else f) t.stack; state = Suspended }
let rec string_of_expr = function
  | Int n -> string_of_int n | Var x -> x
  | Add (a,b) -> infix "+" a b | Sub (a,b) -> infix "-" a b
  | Mul (a,b) -> infix "*" a b | Eq (a,b) -> infix "=" a b | Lt (a,b) -> infix "<" a b
and infix op a b = "(" ^ string_of_expr a ^ op ^ string_of_expr b ^ ")"
