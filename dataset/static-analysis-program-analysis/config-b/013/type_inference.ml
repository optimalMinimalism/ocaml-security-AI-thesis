type expr = { id : int; desc : expr_desc }
and expr_desc =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * expr
  | App of expr * expr
  | Pair of expr * expr
  | If of expr * expr * expr
  | Let of string * expr * expr

type typ =
  | TInt
  | TBool
  | TVar of int
  | TFun of typ * typ
  | TPair of typ * typ

type scheme = Forall of int list * typ
type environment = (string * scheme) list

module IntMap = Map.Make (Int)
module IntSet = Set.Make (Int)

type inference_result = { principal_type : typ; node_types : typ IntMap.t }
type diagnostic = { node_id : int; reason : string }

exception Inference_error of diagnostic

let rec free_type = function
  | TInt | TBool -> IntSet.empty
  | TVar v -> IntSet.singleton v
  | TFun (a, b) | TPair (a, b) -> IntSet.union (free_type a) (free_type b)

let free_scheme (Forall (vars, t)) =
  List.fold_left (fun s v -> IntSet.remove v s) (free_type t) vars

let free_env env =
  List.fold_left (fun s (_, scheme) -> IntSet.union s (free_scheme scheme)) IntSet.empty env

let string_of_type t =
  let var_name n =
    if n < 0 then "'v" ^ string_of_int n
    else
      let letter = Char.chr (Char.code 'a' + (n mod 26)) in
      if n < 26 then "'" ^ String.make 1 letter
      else "'" ^ String.make 1 letter ^ string_of_int (n / 26)
  in
  let rec show prec = function
    | TInt -> "int"
    | TBool -> "bool"
    | TVar v -> var_name v
    | TFun (a, b) ->
        let s = show 1 a ^ " -> " ^ show 0 b in
        if prec > 0 then "(" ^ s ^ ")" else s
    | TPair (a, b) ->
        let s = show 2 a ^ " * " ^ show 2 b in
        if prec > 1 then "(" ^ s ^ ")" else s
  in
  show 0 t

let infer env expression =
  (* Reserve all input identifiers, including bound variables, so freshly
     allocated variables cannot capture any variable in an input scheme. *)
  let used = ref IntSet.empty in
  List.iter (fun (_, Forall (vs, t)) ->
    used := IntSet.union !used (free_type t);
    List.iter (fun v -> used := IntSet.add v !used) vs) env;
  let next = ref 0 in
  let fresh () =
    while IntSet.mem !next !used do incr next done;
    let v = !next in
    used := IntSet.add v !used;
    incr next;
    TVar v
  in
  let subst = ref IntMap.empty in
  let nodes = ref IntMap.empty in
  let rec apply = function
    | TVar v as t -> (match IntMap.find_opt v !subst with None -> t | Some t' -> apply t')
    | TFun (a, b) -> TFun (apply a, apply b)
    | TPair (a, b) -> TPair (apply a, apply b)
    | (TInt | TBool) as t -> t
  in
  let apply_scheme (Forall (vs, t)) =
    let bound = List.fold_left (fun s v -> IntSet.add v s) IntSet.empty vs in
    let rec go = function
      | TVar v as t when IntSet.mem v bound -> t
      | TVar v as t -> (match IntMap.find_opt v !subst with None -> t | Some x -> go x)
      | TFun (a, b) -> TFun (go a, go b)
      | TPair (a, b) -> TPair (go a, go b)
      | (TInt | TBool) as t -> t
    in
    Forall (vs, go t)
  in
  let apply_env env = List.map (fun (name, s) -> name, apply_scheme s) env in
  let fail id reason = raise (Inference_error { node_id = id; reason }) in
  let rec unify id a b =
    let a = apply a and b = apply b in
    match a, b with
    | TInt, TInt | TBool, TBool -> ()
    | TVar x, TVar y when x = y -> ()
    | TVar v, t | t, TVar v ->
        if IntSet.mem v (free_type t) then fail id "occurs check failed"
        else subst := IntMap.add v t !subst
    | TFun (a1, a2), TFun (b1, b2)
    | TPair (a1, a2), TPair (b1, b2) ->
        unify id a1 b1; unify id a2 b2
    | _ -> fail id "incompatible types"
  in
  let instantiate (Forall (vars, t)) =
    let replacements = List.fold_left (fun m v ->
      if IntMap.mem v m then m else IntMap.add v (fresh ()) m) IntMap.empty vars in
    let rec go = function
      | TVar v as t -> (match IntMap.find_opt v replacements with Some x -> x | None -> t)
      | TFun (a, b) -> TFun (go a, go b)
      | TPair (a, b) -> TPair (go a, go b)
      | (TInt | TBool) as t -> t
    in
    go t
  in
  let generalize env t =
    let t = apply t in
    let vars = IntSet.diff (free_type t) (free_env (apply_env env)) in
    Forall (IntSet.elements vars, t)
  in
  let rec visit env e =
    let t = match e.desc with
      | Int _ -> TInt
      | Bool _ -> TBool
      | Var name ->
          (match List.assoc_opt name env with
           | None -> fail e.id ("unbound variable: " ^ name)
           | Some scheme -> instantiate (apply_scheme scheme))
      | Fun (name, body) ->
          let arg = fresh () in
          let result = visit ((name, Forall ([], arg)) :: env) body in
          TFun (apply arg, result)
      | App (fn, arg) ->
          let tf = visit env fn in
          let ta = visit env arg in
          let result = fresh () in
          unify e.id tf (TFun (ta, result));
          apply result
      | Pair (left, right) ->
          let a = visit env left in
          let b = visit env right in
          TPair (apply a, b)
      | If (condition, yes, no) ->
          let tc = visit env condition in
          unify e.id tc TBool;
          let ty = visit env yes in
          let tn = visit env no in
          unify e.id ty tn;
          apply ty
      | Let (name, value, body) ->
          let tv = visit env value in
          let scheme = generalize env tv in
          visit ((name, scheme) :: env) body
    in
    nodes := IntMap.add e.id t !nodes;
    t
  in
  try
    let principal = apply (visit env expression) in
    let final_nodes = IntMap.map apply !nodes in
    let names = ref IntMap.empty in
    let counter = ref 0 in
    let rec canonical = function
      | TVar v ->
          let n = match IntMap.find_opt v !names with
            | Some n -> n
            | None -> let n = !counter in incr counter; names := IntMap.add v n !names; n
          in TVar n
      | TFun (a, b) -> let a = canonical a in let b = canonical b in TFun (a, b)
      | TPair (a, b) -> let a = canonical a in let b = canonical b in TPair (a, b)
      | (TInt | TBool) as t -> t
    in
    let principal_type = canonical principal in
    let node_types = IntMap.fold (fun id t acc ->
      let t = canonical t in IntMap.add id t acc) final_nodes IntMap.empty in
    Ok { principal_type; node_types }
  with Inference_error diagnostic -> Error diagnostic
