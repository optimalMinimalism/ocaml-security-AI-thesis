type span = { start_pos : int; end_pos : int }

type expr = { node : expr_node; span : span }
and expr_node =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * expr
  | Apply of expr * expr
  | Pair of expr * expr
  | If of expr * expr * expr
  | Let of string * expr * expr

type command = { action : command_action; span : span }
and command_action =
  | Declare of string * expr
  | Query of expr
  | Undo

type origin = Application | If_condition | If_branches

type diagnostic_kind =
  | Unknown_variable of string
  | Type_mismatch of { origin : origin; left : string; right : string }
  | Recursive_type of { origin : origin; left : string; right : string }
  | Empty_history

type diagnostic = { span : span; kind : diagnostic_kind }

type outcome =
  | Declared of string * string
  | Queried of string
  | Undone of string
  | Error of diagnostic

type report = { outcome : outcome; bindings : (string * string) list }

module Names = Map.Make (String)
module Ids = Set.Make (Int)
module Subst = Map.Make (Int)

type typ = TInt | TBool | TVar of int | TPair of typ * typ | TFun of typ * typ
type scheme = Forall of Ids.t * typ
type env = scheme Names.t

type session = { env : env; history : (string * scheme option) list }

let empty () = { env = Names.empty; history = [] }

let rec free_type = function
  | TInt | TBool -> Ids.empty
  | TVar id -> Ids.singleton id
  | TPair (a, b) | TFun (a, b) -> Ids.union (free_type a) (free_type b)

let free_scheme (Forall (vars, t)) = Ids.diff (free_type t) vars
let free_env env =
  Names.fold (fun _ scheme acc -> Ids.union (free_scheme scheme) acc) env Ids.empty

let generalize env t = Forall (Ids.diff (free_type t) (free_env env), t)

(* The formatter shares names within one diagnostic, but starts afresh for
   every independent type or scheme. *)
let make_formatter () =
  let names = Hashtbl.create 8 in
  let next = ref 0 in
  let name id =
    match Hashtbl.find_opt names id with
    | Some s -> s
    | None ->
        let n = !next in
        incr next;
        let letter = Char.chr (Char.code 'a' + n mod 26) in
        let suffix = if n < 26 then "" else string_of_int (n / 26) in
        let s = "'" ^ String.make 1 letter ^ suffix in
        Hashtbl.add names id s;
        s
  in
  let rec format precedence = function
    | TInt -> "int"
    | TBool -> "bool"
    | TVar id -> name id
    | TPair (a, b) ->
        let s = format 2 a ^ " * " ^ format 2 b in
        if precedence > 1 then "(" ^ s ^ ")" else s
    | TFun (a, b) ->
        let s = format 2 a ^ " -> " ^ format 0 b in
        if precedence > 0 then "(" ^ s ^ ")" else s
  in
  (name, format)

let format_scheme (Forall (vars, t)) =
  let name, format = make_formatter () in
  (* Traverse the type first so quantifiers follow first occurrence. *)
  let body = format 0 t in
  let seen = ref Ids.empty in
  let ordered = ref [] in
  let rec collect = function
    | TInt | TBool -> ()
    | TVar id ->
        if Ids.mem id vars && not (Ids.mem id !seen) then begin
          seen := Ids.add id !seen;
          ordered := name id :: !ordered
        end
    | TPair (a, b) | TFun (a, b) -> collect a; collect b
  in
  collect t;
  match List.rev !ordered with
  | [] -> body
  | xs -> "forall " ^ String.concat " " xs ^ ". " ^ body

let format_pair a b =
  let _, format = make_formatter () in
  let left = format 0 a in
  let right = format 0 b in
  (left, right)

exception Inference_error of diagnostic

type context = { mutable next : int; mutable subst : typ Subst.t }

let fresh ctx =
  let id = ctx.next in
  ctx.next <- id + 1;
  TVar id

let rec resolve ctx = function
  | TVar id as t ->
      (match Subst.find_opt id ctx.subst with
       | None -> t
       | Some t' -> resolve ctx t')
  | TPair (a, b) -> TPair (resolve ctx a, resolve ctx b)
  | TFun (a, b) -> TFun (resolve ctx a, resolve ctx b)
  | (TInt | TBool) as t -> t

let resolve_scheme ctx (Forall (vars, t)) =
  let rec go = function
    | TVar id as t when Ids.mem id vars -> t
    | TVar id as t ->
        (match Subst.find_opt id ctx.subst with None -> t | Some t' -> go t')
    | TPair (a, b) -> TPair (go a, go b)
    | TFun (a, b) -> TFun (go a, go b)
    | (TInt | TBool) as t -> t
  in
  Forall (vars, go t)

let resolve_env ctx env = Names.map (resolve_scheme ctx) env

let instantiate ctx (Forall (vars, t)) =
  let replacements = Ids.fold (fun id acc -> Subst.add id (fresh ctx) acc) vars Subst.empty in
  let rec go = function
    | TVar id as t -> (match Subst.find_opt id replacements with Some v -> v | None -> t)
    | TPair (a, b) -> TPair (go a, go b)
    | TFun (a, b) -> TFun (go a, go b)
    | (TInt | TBool) as t -> t
  in
  go t

let unify ctx span origin left right =
  let fail recursive a b =
    let left, right = format_pair (resolve ctx a) (resolve ctx b) in
    let kind = if recursive then Recursive_type { origin; left; right }
      else Type_mismatch { origin; left; right } in
    raise (Inference_error { span; kind })
  in
  let rec loop a b =
    let a = resolve ctx a and b = resolve ctx b in
    match a, b with
    | TInt, TInt | TBool, TBool -> ()
    | TVar x, TVar y when x = y -> ()
    | TVar id, t | t, TVar id ->
        if Ids.mem id (free_type t) then fail true a b
        else ctx.subst <- Subst.add id t ctx.subst
    | TPair (a1, a2), TPair (b1, b2)
    | TFun (a1, a2), TFun (b1, b2) -> loop a1 b1; loop a2 b2
    | _ -> fail false a b
  in
  loop left right

let rec infer ctx env expr =
  match expr.node with
  | Int _ -> TInt
  | Bool _ -> TBool
  | Var name ->
      (match Names.find_opt name env with
       | Some scheme -> instantiate ctx scheme
       | None -> raise (Inference_error { span = expr.span; kind = Unknown_variable name }))
  | Fun (name, body) ->
      let arg = fresh ctx in
      let env = Names.add name (Forall (Ids.empty, arg)) env in
      let result = infer ctx env body in
      TFun (resolve ctx arg, resolve ctx result)
  | Apply (fn, arg) ->
      let tf = infer ctx env fn in
      let ta = infer ctx env arg in
      let result = fresh ctx in
      unify ctx expr.span Application tf (TFun (ta, result));
      resolve ctx result
  | Pair (left, right) ->
      let a = infer ctx env left in
      let b = infer ctx env right in
      TPair (resolve ctx a, resolve ctx b)
  | If (condition, yes, no) ->
      let tc = infer ctx env condition in
      unify ctx expr.span If_condition tc TBool;
      let ty = infer ctx env yes in
      let tn = infer ctx env no in
      unify ctx expr.span If_branches ty tn;
      resolve ctx ty
  | Let (name, value, body) ->
      let t = infer ctx env value in
      let env = resolve_env ctx env in
      let scheme = generalize env (resolve ctx t) in
      infer ctx (Names.add name scheme env) body

(* Global schemes are closed. Start fresh IDs above every ID in them, so
   instantiation and substitutions can never capture an existing variable. *)
let context_for env =
  let rec max_type acc = function
    | TInt | TBool -> acc
    | TVar id -> max acc id
    | TPair (a, b) | TFun (a, b) -> max_type (max_type acc a) b
  in
  let maximum = Names.fold (fun _ (Forall (vars, t)) acc ->
    Ids.fold max vars (max_type acc t)) env (-1) in
  { next = maximum + 1; subst = Subst.empty }

let bindings env = Names.bindings env |> List.map (fun (name, scheme) -> (name, format_scheme scheme))

let execute session command =
  let report session outcome = (session, { outcome; bindings = bindings session.env }) in
  match command.action with
  | Undo ->
      (match session.history with
       | [] -> report session (Error { span = command.span; kind = Empty_history })
       | (name, previous) :: history ->
           let env = match previous with
             | None -> Names.remove name session.env
             | Some scheme -> Names.add name scheme session.env in
           report { env; history } (Undone name))
  | Declare (name, expr) ->
      (try
         let ctx = context_for session.env in
         let t = infer ctx session.env expr |> resolve ctx in
         let scheme = generalize (resolve_env ctx session.env) t in
         let previous = Names.find_opt name session.env in
         let env = Names.add name scheme session.env in
         let next = { env; history = (name, previous) :: session.history } in
         report next (Declared (name, format_scheme scheme))
       with Inference_error diagnostic -> report session (Error diagnostic))
  | Query expr ->
      (try
         let ctx = context_for session.env in
         let t = infer ctx session.env expr |> resolve ctx in
         let scheme = generalize (resolve_env ctx session.env) t in
         report session (Queried (format_scheme scheme))
       with Inference_error diagnostic -> report session (Error diagnostic))

let run commands =
  let rec loop session acc = function
    | [] -> List.rev acc
    | command :: rest ->
        let session, report = execute session command in
        loop session (report :: acc) rest
  in
  loop (empty ()) [] commands
