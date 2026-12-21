type choice = { id : int; feature : string; value : bool }
type element = Constraint of string | Choice of choice
type assignment = (string * bool) list

let model_elements m = List.map (fun (n,_) -> Constraint n) m.Syntax.constraints

let assignments m elements =
  let rec eval env = function
    | Syntax.Var n -> List.assoc n env | Syntax.Bool b -> b | Syntax.Not e -> not (eval env e)
    | Syntax.And (a,b) -> eval env a && eval env b | Syntax.Or (a,b) -> eval env a || eval env b
    | Syntax.Imp (a,b) -> not (eval env a) || eval env b in
  let valid env = List.for_all (function
    | Constraint n -> eval env (List.assoc n m.Syntax.constraints)
    | Choice c -> List.assoc c.feature env = c.value) elements in
  let rec enumerate prefix = function
    | [] -> let env = List.rev prefix in if valid env then [env] else []
    | n::rest -> enumerate ((n,false)::prefix) rest @ enumerate ((n,true)::prefix) rest in
  enumerate [] m.Syntax.features

let minimize property elements =
  let rec loop kept = function
    | [] -> List.rev kept
    | x::xs -> let without = List.rev_append kept xs in
        if property without then loop kept xs else loop (x::kept) xs in
  loop [] elements

let minimal_unsat m elements = minimize (fun es -> assignments m es = []) elements
let explanation m elements feature value =
  minimize (fun es -> List.for_all (fun env -> List.assoc feature env = value) (assignments m es)) elements
