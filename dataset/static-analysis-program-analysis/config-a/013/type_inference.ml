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

type typ = TInt | TBool | TVar of int | TFun of typ * typ | TPair of typ * typ
type scheme = Forall of int list * typ
type environment = (string * scheme) list
module Node_map = Map.Make (Int)
module Int_set = Set.Make (Int)
module Int_map = Map.Make (Int)

type inference_result = { principal_type : typ; node_types : typ Node_map.t }
type diagnostic = { node_id : int; reason : string }
exception Type_error of diagnostic

let rec free_type = function
  | TInt | TBool -> Int_set.empty
  | TVar v -> Int_set.singleton v
  | TFun (a, b) | TPair (a, b) -> Int_set.union (free_type a) (free_type b)

let free_scheme (Forall (vars, t)) =
  List.fold_left (fun s v -> Int_set.remove v s) (free_type t) vars

let free_env env =
  (* Only the first binding of a name is visible. *)
  let rec loop seen acc = function
    | [] -> acc
    | (name, scheme) :: rest ->
        if List.mem name seen then loop seen acc rest
        else loop (name :: seen) (Int_set.union acc (free_scheme scheme)) rest
  in
  loop [] Int_set.empty env

let infer env expression =
  let used = List.fold_left (fun s (_, Forall (vs, t)) ->
      List.fold_left (fun s v -> Int_set.add v s) (Int_set.union s (free_type t)) vs)
      Int_set.empty env in
  let next = ref 0 in
  let used = ref used in
  let fresh () =
    while Int_set.mem !next !used do incr next done;
    let v = !next in
    used := Int_set.add v !used;
    incr next;
    TVar v
  in
  let subst = ref Int_map.empty in
  let nodes = ref Node_map.empty in
  let rec apply = function
    | TVar v as t -> (match Int_map.find_opt v !subst with None -> t | Some t' -> apply t')
    | TFun (a, b) -> TFun (apply a, apply b)
    | TPair (a, b) -> TPair (apply a, apply b)
    | (TInt | TBool) as t -> t
  in
  let rec unify id a b =
    let a = apply a and b = apply b in
    match a, b with
    | TInt, TInt | TBool, TBool -> ()
    | TVar x, TVar y when x = y -> ()
    | TVar x, t | t, TVar x ->
        if Int_set.mem x (free_type t) then
          raise (Type_error { node_id = id; reason = "occurs check failed: infinite type" });
        subst := Int_map.add x t !subst
    | TFun (a, b), TFun (c, d) | TPair (a, b), TPair (c, d) ->
        unify id a c; unify id b d
    | _ -> raise (Type_error { node_id = id; reason = "incompatible types" })
  in
  let apply_scheme (Forall (vars, t)) =
    (* Quantified variables are protected from substitutions. *)
    let rec go = function
      | TVar v as t when List.mem v vars -> t
      | TVar v as t -> (match Int_map.find_opt v !subst with None -> t | Some t' -> go t')
      | TFun (a, b) -> TFun (go a, go b)
      | TPair (a, b) -> TPair (go a, go b)
      | (TInt | TBool) as t -> t
    in Forall (vars, go t)
  in
  let instantiate (Forall (vars, t)) =
    let replacements = List.fold_left (fun m v -> Int_map.add v (fresh ()) m) Int_map.empty vars in
    let rec go = function
      | TVar v as t -> (match Int_map.find_opt v replacements with Some t' -> t' | None -> t)
      | TFun (a, b) -> TFun (go a, go b)
      | TPair (a, b) -> TPair (go a, go b)
      | (TInt | TBool) as t -> t
    in go t
  in
  let rec visit env e =
    let t = match e.desc with
      | Int _ -> TInt
      | Bool _ -> TBool
      | Var name ->
          (match List.assoc_opt name env with
           | Some scheme -> instantiate scheme
           | None -> raise (Type_error { node_id = e.id; reason = "unbound variable: " ^ name }))
      | Fun (name, body) ->
          let arg = fresh () in
          let result = visit ((name, Forall ([], arg)) :: env) body in
          TFun (apply arg, result)
      | App (fn, arg) ->
          let ft = visit env fn in
          let at = visit env arg in
          let result = fresh () in
          unify e.id ft (TFun (at, result)); apply result
      | Pair (a, b) ->
          let ta = visit env a in
          let tb = visit env b in
          TPair (ta, tb)
      | If (condition, yes, no) ->
          let ct = visit env condition in
          unify condition.id ct TBool;
          let yt = visit env yes in
          let nt = visit env no in
          unify e.id yt nt; apply yt
      | Let (name, value, body) ->
          let vt = apply (visit env value) in
          let env' = List.map (fun (n, s) -> n, apply_scheme s) env in
          let quantified = Int_set.elements (Int_set.diff (free_type vt) (free_env env')) in
          visit ((name, Forall (quantified, vt)) :: env') body
    in
    nodes := Node_map.add e.id t !nodes;
    t
  in
  try
    let t = visit env expression in
    Ok { principal_type = apply t; node_types = Node_map.map apply !nodes }
  with Type_error d -> Error d

let format_result result =
  let names = Hashtbl.create 16 in
  let count = ref 0 in
  let name v =
    match Hashtbl.find_opt names v with
    | Some s -> s
    | None ->
        let n = !count in incr count;
        let letter = Char.chr (Char.code 'a' + n mod 26) in
        let suffix = if n < 26 then "" else string_of_int (n / 26) in
        let s = "'" ^ String.make 1 letter ^ suffix in
        Hashtbl.add names v s; s
  in
  let rec format = function
    | TInt -> "int"
    | TBool -> "bool"
    | TVar v -> name v
    | TFun (a, b) ->
        let left = format a in let right = format b in
        "(" ^ left ^ " -> " ^ right ^ ")"
    | TPair (a, b) ->
        let left = format a in let right = format b in
        "(" ^ left ^ " * " ^ right ^ ")"
  in
  let principal = format result.principal_type in
  let lines = Node_map.bindings result.node_types |> List.map (fun (id, t) ->
      let text = format t in Printf.sprintf "%d: %s" id text) in
  String.concat "\n" (("principal: " ^ principal) :: lines)
