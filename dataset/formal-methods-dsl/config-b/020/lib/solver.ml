open Syntax
type choice = { id : int; feature : string; value : bool }
type item = Constraint of string | Choice of choice
type assignment = (string * bool) list

let assignments m =
  let rec build = function
    | [] -> [[]]
    | n::rest -> let tails = build rest in List.map (fun xs -> (n,false)::xs) tails @ List.map (fun xs -> (n,true)::xs) tails
  in build m.features

let rec eval a = function
  | Var n -> List.assoc n a | Bool b -> b | Not e -> not (eval a e)
  | And (x,y) -> eval a x && eval a y | Or (x,y) -> eval a x || eval a y
  | Imp (x,y) -> not (eval a x) || eval a y

let compatible m items a = List.for_all (function
  | Constraint label -> eval a (List.assoc label m.constraints)
  | Choice c -> List.assoc c.feature a = c.value) items
let all_items m choices = List.map (fun (n,_) -> Constraint n) m.constraints @ List.map (fun c -> Choice c) choices
let satisfying m items = List.filter (compatible m items) (assignments m)
let minimal_unsat m items opposite =
  let universe = assignments m in
  let unsat xs = not (List.exists (fun a -> compatible m xs a && match opposite with None -> true | Some (n,b) -> List.assoc n a = b) universe) in
  let rec reduce kept = function
    | [] -> List.rev kept
    | x::rest -> if unsat (List.rev_append kept rest) then reduce kept rest else reduce (x::kept) rest
  in reduce [] items
