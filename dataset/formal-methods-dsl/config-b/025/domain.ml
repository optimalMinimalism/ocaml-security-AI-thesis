open Ast

module M = Map.Make (String)

type interval = bound * bound
type t = Bottom | Env of interval M.t

let compare_bound a b =
  match a, b with
  | Neg_inf, Neg_inf | Pos_inf, Pos_inf -> 0
  | Neg_inf, _ | _, Pos_inf -> -1
  | Pos_inf, _ | _, Neg_inf -> 1
  | Finite x, Finite y -> Z.compare x y

let min_bound a b = if compare_bound a b <= 0 then a else b
let max_bound a b = if compare_bound a b >= 0 then a else b
let equal_bound a b = compare_bound a b = 0
let equal_interval (a, b) (c, d) = equal_bound a c && equal_bound b d

let valid (lo, hi) =
  compare_bound lo hi <= 0 && lo <> Pos_inf && hi <> Neg_inf

let equal a b =
  match a, b with
  | Bottom, Bottom -> true
  | Env a, Env b -> M.equal equal_interval a b
  | _ -> false

let hull (a, b) (c, d) = (min_bound a c, max_bound b d)

let pairwise f a b =
  M.mapi (fun x i -> f i (M.find x b)) a

let join a b =
  match a, b with
  | Bottom, x | x, Bottom -> x
  | Env a, Env b -> Env (pairwise hull a b)

let widen a b =
  match a, b with
  | Bottom, x -> x
  | x, Bottom -> x
  | Env a, Env b ->
      Env (pairwise
        (fun (lo, hi) (lo', hi') ->
          ((if compare_bound lo' lo < 0 then Neg_inf else lo),
           (if compare_bound hi' hi > 0 then Pos_inf else hi))) a b)

let narrow a b =
  match a, b with
  | Bottom, _ | _, Bottom -> Bottom
  | Env a, Env b ->
      Env (pairwise
        (fun (lo, hi) (lo', hi') ->
          ((if lo = Neg_inf then lo' else lo),
           (if hi = Pos_inf then hi' else hi))) a b)

let neg_bound = function
  | Neg_inf -> Pos_inf
  | Pos_inf -> Neg_inf
  | Finite n -> Finite (Z.neg n)

let add_bound a b =
  match a, b with
  | Finite x, Finite y -> Finite (Z.add x y)
  | Neg_inf, Pos_inf | Pos_inf, Neg_inf ->
      invalid_arg "somma di estremi incompatibili"
  | Neg_inf, _ | _, Neg_inf -> Neg_inf
  | Pos_inf, _ | _, Pos_inf -> Pos_inf

let neg_interval (lo, hi) = (neg_bound hi, neg_bound lo)
let add_interval (lo, hi) (lo', hi') =
  (add_bound lo lo', add_bound hi hi')

let rec eval env = function
  | Const n -> (Finite n, Finite n)
  | Var (x, _) -> M.find x env
  | Add (a, b) -> add_interval (eval env a) (eval env b)
  | Sub (a, b) -> add_interval (eval env a) (neg_interval (eval env b))
  | Neg e -> neg_interval (eval env e)

let assign state (x, _) expr =
  match state with
  | Bottom -> Bottom
  | Env env -> Env (M.add x (eval env expr) env)

let restrict state x (lo', hi') =
  match state with
  | Bottom -> Bottom
  | Env env ->
      let lo, hi = M.find x env in
      let i = (max_bound lo lo', min_bound hi hi') in
      if valid i then Env (M.add x i env) else Bottom

let exclude state x k =
  match state with
  | Bottom -> Bottom
  | Env env ->
      let lo, hi = M.find x env in
      if equal_bound lo (Finite k) then
        restrict state x (Finite (Z.succ k), Pos_inf)
      else if equal_bound hi (Finite k) then
        restrict state x (Neg_inf, Finite (Z.pred k))
      else state

let filter state ((x, _), op, k) truth =
  match op, truth with
  | Le, true | Gt, false -> restrict state x (Neg_inf, Finite k)
  | Lt, true | Ge, false -> restrict state x (Neg_inf, Finite (Z.pred k))
  | Ge, true | Lt, false -> restrict state x (Finite k, Pos_inf)
  | Gt, true | Le, false -> restrict state x (Finite (Z.succ k), Pos_inf)
  | Eq, true -> restrict state x (Finite k, Finite k)
  | Eq, false -> exclude state x k

let is_bottom = function Bottom -> true | Env _ -> false

let classify state condition =
  if is_bottom state then "irraggiungibile"
  else if is_bottom (filter state condition false) then "dimostrata"
  else if is_bottom (filter state condition true) then "contraddetta"
  else "indeterminata"

(* Decimal strings preserve arbitrary-precision endpoints in Yojson.Basic. *)
let bound_json = function
  | Neg_inf -> `String "-inf"
  | Pos_inf -> `String "+inf"
  | Finite n -> `String (Z.to_string n)

let to_json = function
  | Bottom -> `Assoc ["reachable", `Bool false]
  | Env env ->
      let variables = M.bindings env |> List.map (fun (x, (lo, hi)) ->
        x, `Assoc ["lower", bound_json lo; "upper", bound_json hi]) in
      `Assoc ["reachable", `Bool true; "variables", `Assoc variables]
