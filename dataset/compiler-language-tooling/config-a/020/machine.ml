type expr = Int of int | Var of string | Add of expr * expr | Sub of expr * expr | Mul of expr * expr | Eq of expr * expr | Lt of expr * expr
type instruction = Set of string * expr | Jump of int | Branch of expr * int * int | Call of string * string * expr list | Return of expr | Emit of expr
type func = { name : string; params : string list; body : instruction array }
type program = { functions : func list; entry : string; args : int list }
type frame = { id : int; func : string; pc : int; locals : (string * int) list; destination : string option }
type status = Ready | Suspended | Terminated | Error of string
type state = { stack : frame list; output : int list; status : status; next_id : int }

let find_func p name = match List.find_opt (fun f -> f.name = name) p.functions with Some f -> Ok f | None -> Error ("funzione assente: " ^ name)
let bind f args = if List.length f.params <> List.length args then Error ("arità errata: " ^ f.name) else Ok (List.combine f.params args)
let create p =
  let base = { stack = []; output = []; status = Ready; next_id = 1 } in
  match find_func p p.entry with
  | Error e -> { base with status = Error e }
  | Ok f -> (match bind f p.args with Error e -> { base with status = Error e } | Ok locals -> { base with stack = [{ id = 0; func = f.name; pc = 0; locals; destination = None }] })
let set_local f name value = { f with locals = (name, value) :: List.remove_assoc name f.locals }
let rec eval f = function
  | Int n -> Ok n
  | Var x -> (match List.assoc_opt x f.locals with Some n -> Ok n | None -> Error ("variabile assente: " ^ x))
  | Add (a,b) -> binary f a b ( + )
  | Sub (a,b) -> binary f a b ( - )
  | Mul (a,b) -> binary f a b ( * )
  | Eq (a,b) -> binary f a b (fun x y -> if x = y then 1 else 0)
  | Lt (a,b) -> binary f a b (fun x y -> if x < y then 1 else 0)
and binary f a b op = match eval f a with Error e -> Error e | Ok x -> match eval f b with Error e -> Error e | Ok y -> Ok (op x y)
let instruction p s = match s.stack with
  | [] -> Error "stack vuoto"
  | f :: _ -> (match find_func p f.func with Error e -> Error e | Ok fn -> if f.pc < 0 || f.pc >= Array.length fn.body then Error (Printf.sprintf "indice fuori dal corpo: %s:%d" f.func f.pc) else Ok fn.body.(f.pc))
let step p s =
  let fail e = { s with status = Error e } in
  match s.status with Terminated | Error _ -> s | Ready | Suspended ->
  match s.stack with [] -> fail "stack vuoto" | f :: rest ->
  match instruction p s with Error e -> fail e | Ok ins ->
  let advance frame = { s with stack = frame :: rest; status = Suspended } in
  let next frame = { frame with pc = frame.pc + 1 } in
  match ins with
  | Set (x,e) -> (match eval f e with Error e -> fail e | Ok v -> advance (next (set_local f x v)))
  | Jump pc -> advance { f with pc }
  | Branch (e,t,n) -> (match eval f e with Error e -> fail e | Ok v -> advance { f with pc = if v <> 0 then t else n })
  | Emit e -> (match eval f e with Error e -> fail e | Ok v -> { (advance (next f)) with output = s.output @ [v] })
  | Return e -> (match eval f e with Error e -> fail e | Ok v -> match rest, f.destination with
      | [], _ -> { s with stack = []; status = Terminated }
      | caller :: tail, Some dest -> { s with stack = next (set_local caller dest v) :: tail; status = Suspended }
      | _ -> fail "destinazione di ritorno assente")
  | Call (dest,name,args) ->
      let rec values acc = function [] -> Ok (List.rev acc) | e :: es -> match eval f e with Error e -> Error e | Ok v -> values (v :: acc) es in
      (match values [] args with Error e -> fail e | Ok vs -> match find_func p name with Error e -> fail e | Ok fn -> match bind fn vs with Error e -> fail e | Ok locals ->
        let callee = { id = s.next_id; func = name; pc = 0; locals; destination = Some dest } in
        { s with stack = callee :: f :: rest; next_id = s.next_id + 1; status = Suspended })
