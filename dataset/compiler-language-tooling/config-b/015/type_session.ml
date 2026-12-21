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

type constraint_origin = Application | If_condition | If_branches

type diagnostic_kind =
  | Unknown_variable of string
  | Type_mismatch of { origin : constraint_origin; left : string; right : string }
  | Recursive_type of { origin : constraint_origin; left : string; right : string }
  | Empty_history

type diagnostic = { span : span; kind : diagnostic_kind }
type outcome = Declared of string * string | Queried of string | Undone of string | Error of diagnostic
type report = { outcome : outcome; bindings : (string * string) list }

module StringMap = Map.Make (String)
module IntSet = Set.Make (Int)
module IntMap = Map.Make (Int)

type ty =
  | TInt
  | TBool
  | TPair of ty * ty
  | TFun of ty * ty
  | TVar of variable ref
and variable = Unbound of int | Link of ty

type scheme = { quantified : IntSet.t; body : ty }
type env = scheme StringMap.t

type session = { env : env; history : (string * scheme option) list }

let empty () = { env = StringMap.empty; history = [] }

(* IDs are local to an inference, and never appear in reports. Global schemes
   are closed and are always instantiated before being used. *)
let fresh counter =
  let id = !counter in
  incr counter;
  TVar (ref (Unbound id))

let rec repr = function
  | TVar ({ contents = Link t } as r) ->
      let t' = repr t in
      r := Link t';
      t'
  | t -> t

let rec free_type t =
  match repr t with
  | TInt | TBool -> IntSet.empty
  | TVar { contents = Unbound id } -> IntSet.singleton id
  | TVar { contents = Link _ } -> assert false
  | TPair (a, b) | TFun (a, b) -> IntSet.union (free_type a) (free_type b)

let free_scheme s = IntSet.diff (free_type s.body) s.quantified
let free_env env =
  StringMap.fold (fun _ s acc -> IntSet.union (free_scheme s) acc) env IntSet.empty

let generalize env body =
  { quantified = IntSet.diff (free_type body) (free_env env); body }

let instantiate counter s =
  let replacements = ref IntMap.empty in
  let rec copy t =
    match repr t with
    | TInt -> TInt
    | TBool -> TBool
    | TPair (a, b) -> TPair (copy a, copy b)
    | TFun (a, b) -> TFun (copy a, copy b)
    | TVar { contents = Unbound id } when IntSet.mem id s.quantified ->
        (match IntMap.find_opt id !replacements with
         | Some t -> t
         | None ->
             let t = fresh counter in
             replacements := IntMap.add id t !replacements;
             t)
    | TVar { contents = Unbound _ } as t -> t
    | TVar { contents = Link _ } -> assert false
  in
  copy s.body

let variable_name n =
  let letter = Char.chr (Char.code 'a' + (n mod 26)) in
  if n < 26 then Printf.sprintf "'%c" letter
  else Printf.sprintf "'%c%d" letter (n / 26)

(* A shared naming table makes the two sides of a diagnostic comparable. *)
let printer () =
  let names = ref IntMap.empty in
  let next = ref 0 in
  let name id =
    match IntMap.find_opt id !names with
    | Some n -> n
    | None ->
        let n = variable_name !next in
        incr next;
        names := IntMap.add id n !names;
        n
  in
  let rec render precedence t =
    match repr t with
    | TInt -> "int"
    | TBool -> "bool"
    | TVar { contents = Unbound id } -> name id
    | TVar { contents = Link _ } -> assert false
    | TPair (a, b) ->
        let left = render 2 a in
        let right = render 2 b in
        let text = left ^ " * " ^ right in
        if precedence > 1 then "(" ^ text ^ ")" else text
    | TFun (a, b) ->
        let left = render 1 a in
        let right = render 0 b in
        let text = left ^ " -> " ^ right in
        if precedence > 0 then "(" ^ text ^ ")" else text
  in
  (render, fun () -> !names)

let show_type t =
  let render, _ = printer () in
  render 0 t

let show_scheme s =
  let render, names = printer () in
  let body = render 0 s.body in
  let ordered =
    IntMap.bindings (names ())
    |> List.filter (fun (id, _) -> IntSet.mem id s.quantified)
    |> List.map snd
  in
  (* IntMap order is internal-ID order, not occurrence order. Sort by the
     canonical names' assigned indices instead by traversing the type. *)
  let seen = ref IntSet.empty in
  let vars = ref [] in
  let rec collect t =
    match repr t with
    | TInt | TBool -> ()
    | TVar { contents = Unbound id } ->
        if IntSet.mem id s.quantified && not (IntSet.mem id !seen) then begin
          seen := IntSet.add id !seen;
          vars := IntMap.find id (names ()) :: !vars
        end
    | TVar { contents = Link _ } -> assert false
    | TPair (a, b) | TFun (a, b) -> collect a; collect b
  in
  let _ = ordered in
  collect s.body;
  match List.rev !vars with
  | [] -> body
  | vs -> "forall " ^ String.concat " " vs ^ ". " ^ body

exception Inference_error of diagnostic
exception Unification_failure of bool

let rec occurs id t =
  match repr t with
  | TInt | TBool -> false
  | TVar { contents = Unbound other } -> id = other
  | TVar { contents = Link _ } -> assert false
  | TPair (a, b) | TFun (a, b) -> occurs id a || occurs id b

let rec unify a b =
  match repr a, repr b with
  | TInt, TInt | TBool, TBool -> ()
  | TVar ({ contents = Unbound x } as r), TVar { contents = Unbound y } when x = y ->
      let _ = r in ()
  | TVar ({ contents = Unbound id } as r), t
  | t, TVar ({ contents = Unbound id } as r) ->
      if occurs id t then raise (Unification_failure true);
      r := Link t
  | TPair (a1, a2), TPair (b1, b2)
  | TFun (a1, a2), TFun (b1, b2) ->
      unify a1 b1;
      unify a2 b2
  | _ -> raise (Unification_failure false)

let constrain span origin a b =
  try unify a b with
  | Unification_failure recursive ->
      let render, _ = printer () in
      let left = render 0 a in
      let right = render 0 b in
      let kind =
        if recursive then Recursive_type { origin; left; right }
        else Type_mismatch { origin; left; right }
      in
      raise (Inference_error { span; kind })

let rec infer counter env expr =
  match expr.node with
  | Int _ -> TInt
  | Bool _ -> TBool
  | Var name ->
      (match StringMap.find_opt name env with
       | Some s -> instantiate counter s
       | None -> raise (Inference_error { span = expr.span; kind = Unknown_variable name }))
  | Fun (name, body) ->
      let arg = fresh counter in
      let env' = StringMap.add name { quantified = IntSet.empty; body = arg } env in
      let result = infer counter env' body in
      TFun (arg, result)
  | Apply (fn, arg) ->
      let fn_type = infer counter env fn in
      let arg_type = infer counter env arg in
      let result = fresh counter in
      constrain expr.span Application fn_type (TFun (arg_type, result));
      result
  | Pair (a, b) ->
      let ta = infer counter env a in
      let tb = infer counter env b in
      TPair (ta, tb)
  | If (condition, yes, no) ->
      let tc = infer counter env condition in
      constrain expr.span If_condition tc TBool;
      let ty = infer counter env yes in
      let tn = infer counter env no in
      constrain expr.span If_branches ty tn;
      ty
  | Let (name, value, body) ->
      let value_type = infer counter env value in
      let scheme = generalize env value_type in
      infer counter (StringMap.add name scheme env) body

let bindings env =
  StringMap.bindings env |> List.map (fun (name, scheme) -> (name, show_scheme scheme))

let execute session command =
  let finish next outcome = (next, { outcome; bindings = bindings next.env }) in
  match command.action with
  | Undo ->
      (match session.history with
       | [] -> finish session (Error { span = command.span; kind = Empty_history })
       | (name, previous) :: history ->
           let env = match previous with
             | None -> StringMap.remove name session.env
             | Some scheme -> StringMap.add name scheme session.env
           in
           finish { env; history } (Undone name))
  | Declare (name, expr) ->
      (try
         let counter = ref 0 in
         let ty = infer counter session.env expr in
         let scheme = generalize session.env ty in
         let previous = StringMap.find_opt name session.env in
         let next = {
           env = StringMap.add name scheme session.env;
           history = (name, previous) :: session.history;
         } in
         finish next (Declared (name, show_scheme scheme))
       with Inference_error diagnostic -> finish session (Error diagnostic))
  | Query expr ->
      (try
         let counter = ref 0 in
         let ty = infer counter session.env expr in
         let scheme = generalize session.env ty in
         finish session (Queried (show_scheme scheme))
       with Inference_error diagnostic -> finish session (Error diagnostic))

let run commands =
  let _, reports =
    List.fold_left
      (fun (session, reports) command ->
        let next, report = execute session command in
        (next, report :: reports))
      (empty (), []) commands
  in
  List.rev reports
