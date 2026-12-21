open Ast
module M = Map.Make(String)
type interval = bound * bound
type env = Bottom | Env of interval M.t

let compare_bound a b = match a,b with
  | Neg_inf,Neg_inf | Pos_inf,Pos_inf -> 0
  | Neg_inf,_ | _,Pos_inf -> -1
  | Pos_inf,_ | _,Neg_inf -> 1
  | Finite x,Finite y -> Z.compare x y
let min_bound a b = if compare_bound a b <= 0 then a else b
let max_bound a b = if compare_bound a b >= 0 then a else b
let valid (l,u) = compare_bound l u <= 0 && l <> Pos_inf && u <> Neg_inf
let equal a b = match a,b with
  | Bottom,Bottom -> true
  | Env a,Env b -> M.equal (fun (l,u) (l',u') -> compare_bound l l'=0 && compare_bound u u'=0) a b
  | _ -> false
let join_interval (l,u) (l',u') = min_bound l l', max_bound u u'
let join a b = match a,b with
  | Bottom,x | x,Bottom -> x
  | Env a,Env b -> Env (M.mapi (fun x i -> join_interval i (M.find x b)) a)
let widen a b = match a,b with
  | Bottom,x -> x
  | x,Bottom -> x
  | Env a,Env b -> Env (M.mapi (fun x (l,u) ->
      let l',u' = M.find x b in
      (if compare_bound l' l < 0 then Neg_inf else l),
      (if compare_bound u' u > 0 then Pos_inf else u)) a)
let narrow a b = match a,b with
  | Bottom,_ | _,Bottom -> Bottom
  | Env a,Env b -> Env (M.mapi (fun x (l,u) ->
      let l',u' = M.find x b in
      (if l = Neg_inf then l' else l), (if u = Pos_inf then u' else u)) a)
let neg = function Neg_inf -> Pos_inf | Pos_inf -> Neg_inf | Finite n -> Finite (Z.neg n)
(* Lower endpoints can only be finite or -inf; upper endpoints finite or +inf. *)
let add_bound a b = match a,b with
  | Finite x,Finite y -> Finite (Z.add x y)
  | Neg_inf,Pos_inf | Pos_inf,Neg_inf -> invalid_arg "somma di infiniti opposti"
  | Neg_inf,_ | _,Neg_inf -> Neg_inf
  | Pos_inf,_ | _,Pos_inf -> Pos_inf
let rec eval m = function
  | Int n -> Finite n,Finite n
  | Var(x,_) -> M.find x m
  | Add(a,b) -> let l,u = eval m a and l',u' = eval m b in add_bound l l',add_bound u u'
  | Sub(a,b) -> let l,u = eval m a and l',u' = eval m b in add_bound l (neg u'),add_bound u (neg l')
let assign env x expression = match env with
  | Bottom -> Bottom
  | Env m -> Env (M.add x (eval m expression) m)
let filter env c truth = match env with
  | Bottom -> Bottom
  | Env m ->
      let l,u = M.find c.variable m in
      let k = Finite c.constant in
      let before = Finite (Z.pred c.constant) and after = Finite (Z.succ c.constant) in
      let lo v = max_bound l v,u and hi v = l,min_bound u v in
      let interval = match c.comparison,truth with
        | Le,true | Gt,false -> hi k
        | Lt,true | Ge,false -> hi before
        | Ge,true | Lt,false -> lo k
        | Gt,true | Le,false -> lo after
        | Eq,true -> max_bound l k,min_bound u k
        | Eq,false ->
            if compare_bound l k=0 then after,u
            else if compare_bound u k=0 then l,before
            else l,u
      in
      if valid interval then Env (M.add c.variable interval m) else Bottom

(* Yojson.Basic has machine-sized integers only. Decimal JSON numbers are
   emitted when representable; larger mathematical integers are strings. *)
let bound_json = function
  | Neg_inf -> `String "-inf"
  | Pos_inf -> `String "+inf"
  | Finite n -> if Z.fits_int n then `Int (Z.to_int n) else `String (Z.to_string n)
let json = function
  | Bottom -> `Assoc ["reachable",`Bool false]
  | Env m -> `Assoc ["reachable",`Bool true; "variables",`Assoc
      (M.bindings m |> List.map (fun (x,(l,u)) -> x,`List [bound_json l;bound_json u]))]
