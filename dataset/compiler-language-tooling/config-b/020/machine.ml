type expr = Int of int | Var of string | Add of expr * expr | Sub of expr * expr | Mul of expr * expr | Eq of expr * expr | Lt of expr * expr

type instr = Set of string * expr | Jump of int | Branch of expr * int * int | Call of string * string * expr list | Return of expr | Emit of expr

type func = { name : string; params : string list; body : instr array }
type program = func list
type position = { func : string; pc : int }
type frame = { id : int; func : string; pc : int; locals : (string * int) list; return_to : string option }
type status = Ready | Suspended | Terminated | Error of string

type state = { program : program; stack : frame list; output : int list; status : status; next_id : int }

let find_func p name = List.find_opt (fun (f : func) -> f.name = name) p
let position s = match s.stack with [] -> None | f :: _ -> Some { func = f.func; pc = f.pc }
let bind name value locals = (name, value) :: List.remove_assoc name locals
let rec eval f = function
  | Int n -> Ok n
  | Var x -> (match List.assoc_opt x f.locals with Some n -> Ok n | None -> Error ("variabile assente: " ^ x))
  | Add (a,b) -> binary f ( + ) a b
  | Sub (a,b) -> binary f ( - ) a b
  | Mul (a,b) -> binary f ( * ) a b
  | Eq (a,b) -> binary f (fun x y -> if x = y then 1 else 0) a b
  | Lt (a,b) -> binary f (fun x y -> if x < y then 1 else 0) a b
and binary f op a b =
  match eval f a with Error e -> Error e | Ok x ->
  match eval f b with Error e -> Error e | Ok y -> Ok (op x y)

let create program entry args =
  let base = { program; stack = []; output = []; status = Ready; next_id = 1 } in
  match find_func program entry with
  | None -> { base with status = Error ("funzione assente: " ^ entry) }
  | Some fn ->
      let frame = { id = 0; func = entry; pc = 0; locals = []; return_to = None } in
      if List.length fn.params <> List.length args then
        { base with stack = [frame]; status = Error ("arita errata: " ^ entry) }
      else
        { base with stack = [{ frame with locals = List.combine fn.params args }] }

let instruction s = match s.stack with
  | [] -> Error "stack vuoto"
  | f :: _ -> match find_func s.program f.func with
    | None -> Error ("funzione assente: " ^ f.func)
    | Some fn -> if f.pc < 0 || f.pc >= Array.length fn.body then Error ("indice fuori dal corpo: " ^ string_of_int f.pc) else Ok fn.body.(f.pc)

let step s =
  match s.status, s.stack with
  | (Terminated | Error _), _ -> s
  | _, [] -> { s with status = Error "stack vuoto" }
  | _, f :: rest ->
    let fail e = { s with status = Error e } in
    let replace f = { s with stack = f :: rest; status = Suspended } in
    let advance f = { f with pc = f.pc + 1 } in
    let rec eval_args = function
      | [] -> Ok []
      | x :: xs -> match eval f x with Error e -> Error e | Ok v ->
        match eval_args xs with Error e -> Error e | Ok vs -> Ok (v :: vs)
    in
    match instruction s with
    | Error e -> fail e
    | Ok ins -> match ins with
      | Set (x,e) -> (match eval f e with Error e -> fail e | Ok v -> replace (advance { f with locals = bind x v f.locals }))
      | Jump pc -> replace { f with pc }
      | Branch (e,t,ff) -> (match eval f e with Error e -> fail e | Ok v -> replace { f with pc = if v <> 0 then t else ff })
      | Emit e -> (match eval f e with Error e -> fail e | Ok v -> { s with stack = advance f :: rest; output = s.output @ [v]; status = Suspended })
      | Call (dest,name,args) ->
        (match eval_args args with Error e -> fail e | Ok values ->
          match find_func s.program name with
          | None -> fail ("funzione assente: " ^ name)
          | Some fn -> if List.length fn.params <> List.length values then fail ("arita errata: " ^ name)
            else let callee = { id = s.next_id; func = name; pc = 0; locals = List.combine fn.params values; return_to = Some dest } in
              { s with stack = callee :: f :: rest; next_id = s.next_id + 1; status = Suspended })
      | Return e -> (match eval f e with Error e -> fail e | Ok v ->
          match rest, f.return_to with
          | [], _ -> { s with stack = []; status = Terminated }
          | caller :: tail, Some dest ->
              let caller = advance { caller with locals = bind dest v caller.locals } in
              { s with stack = caller :: tail; status = Suspended }
          | _ -> fail "destinazione di ritorno assente")

let set_local s id name value =
  let rec update = function
    | [] -> Error "frame assente"
    | f :: rest when f.id = id ->
        if not (List.mem_assoc name f.locals) then Error ("variabile assente: " ^ name)
        else Ok ({ f with locals = bind name value f.locals } :: rest)
    | f :: rest -> match update rest with Error e -> Error e | Ok xs -> Ok (f :: xs)
  in
  match update s.stack with Error e -> Error e | Ok stack -> Ok { s with stack; status = Suspended }
