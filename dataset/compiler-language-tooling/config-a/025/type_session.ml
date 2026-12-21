type span = { start_offset : int; end_offset : int }

type expr = { span : span; node : expr_node }
and expr_node =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * expr
  | Apply of expr * expr
  | Pair of expr * expr
  | If of expr * expr * expr
  | Let of string * expr * expr

type command = { span : span; action : command_action }
and command_action =
  | Declare of string * expr
  | Query of expr
  | Undo

type origin =
  | Variable_lookup
  | Application
  | If_condition
  | If_branches
  | Undo_history

type diagnostic_kind =
  | Unknown_variable of string
  | Constructor_mismatch of { left : string; right : string }
  | Infinite_type of { left : string; right : string }
  | Empty_history

type diagnostic = { span : span; origin : origin; kind : diagnostic_kind }

type outcome =
  | Declared of string * string
  | Queried of string
  | Undone of string
  | Failed of diagnostic

type report = { outcome : outcome; bindings : (string * string) list }

module Names = Map.Make (String)
module Vars = Map.Make (Int)
module Var_set = Set.Make (Int)

type ty = TInt | TBool | TVar of int | TPair of ty * ty | TArrow of ty * ty
type scheme = { bound : Var_set.t; body : ty }
type environment = scheme Names.t

type session = {
  env : environment;
  history : (string * environment) list;
  next : int;
}

let empty () = { env = Names.empty; history = []; next = 0 }

(* This state belongs to one command only. No mutable object is stored in
   a session; even a partially completed unification cannot affect it. *)
type inference = { mutable substitution : ty Vars.t; mutable next : int }

let fresh state =
  let id = state.next in
  state.next <- id + 1;
  TVar id

let rec resolve state = function
  | TVar id as t ->
      (match Vars.find_opt id state.substitution with
       | None -> t
       | Some replacement -> resolve state replacement)
  | TPair (a, b) -> TPair (resolve state a, resolve state b)
  | TArrow (a, b) -> TArrow (resolve state a, resolve state b)
  | (TInt | TBool) as t -> t

let rec free = function
  | TInt | TBool -> Var_set.empty
  | TVar id -> Var_set.singleton id
  | TPair (a, b) | TArrow (a, b) -> Var_set.union (free a) (free b)

let free_environment state env =
  Names.fold
    (fun _ scheme acc ->
      let variables = free (resolve state scheme.body) in
      Var_set.union acc (Var_set.diff variables scheme.bound))
    env Var_set.empty

let generalize state env t =
  let body = resolve state t in
  let bound = Var_set.diff (free body) (free_environment state env) in
  { bound; body }

let instantiate state scheme =
  let replacements =
    Var_set.fold
      (fun id acc -> Vars.add id (fresh state) acc)
      scheme.bound Vars.empty
  in
  let rec copy = function
    | TVar id as t ->
        (match Vars.find_opt id replacements with
         | Some replacement -> replacement
         | None -> resolve state t)
    | TPair (a, b) -> TPair (copy a, copy b)
    | TArrow (a, b) -> TArrow (copy a, copy b)
    | (TInt | TBool) as t -> t
  in
  copy scheme.body

let variable_name index =
  let letter = String.make 1 (Char.chr (Char.code 'a' + index mod 26)) in
  let suffix = if index < 26 then "" else string_of_int (index / 26) in
  "'" ^ letter ^ suffix

(* A renderer assigns names by first occurrence, never by internal ID. *)
let make_renderer () =
  let names = ref Vars.empty in
  let count = ref 0 in
  let name id =
    match Vars.find_opt id !names with
    | Some value -> value
    | None ->
        let value = variable_name !count in
        incr count;
        names := Vars.add id value !names;
        value
  in
  let rec render = function
    | TInt -> "int"
    | TBool -> "bool"
    | TVar id -> name id
    | TPair (a, b) ->
        let left = render a in
        let right = render b in
        "(" ^ left ^ " * " ^ right ^ ")"
    | TArrow (a, b) ->
        let left = render a in
        let right = render b in
        "(" ^ left ^ " -> " ^ right ^ ")"
  in
  render, names

let render_scheme scheme =
  let render, names = make_renderer () in
  let body = render scheme.body in
  let quantified =
    Vars.bindings !names
    |> List.filter (fun (id, _) -> Var_set.mem id scheme.bound)
    |> List.map snd
  in
  (* Recover traversal order, including beyond the first alphabet. *)
  let quantified =
    List.init (Vars.cardinal !names) variable_name
    |> List.filter (fun name -> List.mem name quantified)
  in
  "forall [" ^ String.concat ", " quantified ^ "]. " ^ body

exception Unification_failure of bool
exception Diagnostic of diagnostic

let rec unify state left right =
  match resolve state left, resolve state right with
  | TInt, TInt | TBool, TBool -> ()
  | TVar a, TVar b when a = b -> ()
  | TVar id, t | t, TVar id ->
      if Var_set.mem id (free t) then raise (Unification_failure true);
      state.substitution <- Vars.add id t state.substitution
  | TPair (a, b), TPair (c, d)
  | TArrow (a, b), TArrow (c, d) ->
      unify state a c;
      unify state b d
  | _ -> raise (Unification_failure false)

let constrain state span origin left right =
  try unify state left right with
  | Unification_failure infinite ->
      (* Share names across the two sides so their relationships are visible. *)
      let render, _ = make_renderer () in
      let left = render (resolve state left) in
      let right = render (resolve state right) in
      let kind =
        if infinite then Infinite_type { left; right }
        else Constructor_mismatch { left; right }
      in
      raise (Diagnostic { span; origin; kind })

let rec infer state env (expression : expr) =
  match expression.node with
  | Int _ -> TInt
  | Bool _ -> TBool
  | Var name ->
      (match Names.find_opt name env with
       | Some scheme -> instantiate state scheme
       | None ->
           raise (Diagnostic {
             span = expression.span;
             origin = Variable_lookup;
             kind = Unknown_variable name;
           }))
  | Fun (parameter, body) ->
      let argument = fresh state in
      let local = { bound = Var_set.empty; body = argument } in
      let result = infer state (Names.add parameter local env) body in
      resolve state (TArrow (argument, result))
  | Apply (fn, argument) ->
      let fn_type = infer state env fn in
      let argument_type = infer state env argument in
      let result = fresh state in
      constrain state expression.span Application fn_type
        (TArrow (argument_type, result));
      resolve state result
  | Pair (left, right) ->
      let left_type = infer state env left in
      let right_type = infer state env right in
      resolve state (TPair (left_type, right_type))
  | If (condition, yes, no) ->
      let condition_type = infer state env condition in
      constrain state expression.span If_condition condition_type TBool;
      let yes_type = infer state env yes in
      let no_type = infer state env no in
      constrain state expression.span If_branches yes_type no_type;
      resolve state yes_type
  | Let (name, value, body) ->
      let value_type = infer state env value in
      let scheme = generalize state env value_type in
      infer state (Names.add name scheme env) body

let visible env =
  Names.bindings env
  |> List.map (fun (name, scheme) -> name, render_scheme scheme)

let execute session (command : command) =
  let finish session outcome =
    session, { outcome; bindings = visible session.env }
  in
  match command.action with
  | Undo ->
      (match session.history with
       | [] ->
           finish session (Failed {
             span = command.span; origin = Undo_history; kind = Empty_history;
           })
       | (name, previous_env) :: history ->
           finish { session with env = previous_env; history } (Undone name))
  | Declare _ | Query _ ->
      let state = { substitution = Vars.empty; next = session.next } in
      (try
         match command.action with
         | Declare (name, expression) ->
             let t = infer state session.env expression in
             let scheme = generalize state session.env t in
             let updated = {
               env = Names.add name scheme session.env;
               history = (name, session.env) :: session.history;
               next = state.next;
             } in
             finish updated (Declared (name, render_scheme scheme))
         | Query expression ->
             let t = infer state session.env expression in
             let display = generalize state session.env t in
             finish { session with next = state.next }
               (Queried (render_scheme display))
         | Undo -> assert false
       with Diagnostic diagnostic -> finish session (Failed diagnostic))

let run commands =
  let _, reports =
    List.fold_left
      (fun (session, reports) command ->
        let session, report = execute session command in
        session, report :: reports)
      (empty (), []) commands
  in
  List.rev reports
