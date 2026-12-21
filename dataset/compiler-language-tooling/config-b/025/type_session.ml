type span = { start_pos : int; end_pos : int }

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
  | Type_mismatch of string * string
  | Recursive_type of string * string
  | Empty_history

type diagnostic = {
  span : span;
  origin : origin;
  kind : diagnostic_kind;
}

type outcome =
  | Declared of string * string
  | Queried of string
  | Undone of string
  | Failed of diagnostic

type report = {
  outcome : outcome;
  bindings : (string * string) list;
}

module Names = Map.Make (String)
module Ids = Map.Make (Int)
module Set = Set.Make (Int)

type ty =
  | TInt
  | TBool
  | TVar of int
  | TPair of ty * ty
  | TArrow of ty * ty

type scheme = { quantified : Set.t; body : ty }
type environment = scheme Names.t

type history_entry = {
  name : string;
  previous_environment : environment;
}

type session = {
  environment : environment;
  history : history_entry list;
  next : int;
}

let empty () = { environment = Names.empty; history = []; next = 0 }

let rec free_type = function
  | TInt | TBool -> Set.empty
  | TVar id -> Set.singleton id
  | TPair (left, right) | TArrow (left, right) ->
      Set.union (free_type left) (free_type right)

let free_scheme scheme = Set.diff (free_type scheme.body) scheme.quantified

let free_environment environment =
  Names.fold
    (fun _ scheme found -> Set.union found (free_scheme scheme))
    environment Set.empty

(* Il rinominatore e' locale a ciascuna visualizzazione. Per una diagnostica
   i due tipi condividono il rinominatore, preservando le loro relazioni. *)
let make_printer () =
  let names = Hashtbl.create 16 in
  let order = ref [] in
  let count = ref 0 in
  let variable id =
    match Hashtbl.find_opt names id with
    | Some name -> name
    | None ->
        let index = !count in
        incr count;
        let letter = String.make 1 (Char.chr (Char.code 'a' + index mod 26)) in
        let suffix = if index < 26 then "" else string_of_int (index / 26) in
        let name = "'" ^ letter ^ suffix in
        Hashtbl.add names id name;
        order := (id, name) :: !order;
        name
  in
  let rec render = function
    | TInt -> "int"
    | TBool -> "bool"
    | TVar id -> variable id
    | TPair (left, right) ->
        let left_text = render left in
        let right_text = render right in
        "(" ^ left_text ^ " * " ^ right_text ^ ")"
    | TArrow (left, right) ->
        let left_text = render left in
        let right_text = render right in
        "(" ^ left_text ^ " -> " ^ right_text ^ ")"
  in
  render, (fun () -> List.rev !order)

let render_scheme scheme =
  let render, order = make_printer () in
  let body = render scheme.body in
  let variables =
    List.filter_map
      (fun (id, name) ->
        if Set.mem id scheme.quantified then Some name else None)
      (order ())
  in
  let quantifiers =
    match variables with [] -> "[]" | _ -> String.concat " " variables
  in
  "forall " ^ quantifiers ^ ". " ^ body

let render_types left right =
  let render, _ = make_printer () in
  let left_text = render left in
  let right_text = render right in
  left_text, right_text

(* Ogni comando possiede una sostituzione privata. Nessuna cella mutabile
   entra nell'ambiente persistente o nelle istantanee della cronologia. *)
type inference = {
  mutable substitution : ty Ids.t;
  mutable fresh_id : int;
}

let fresh state =
  let id = state.fresh_id in
  state.fresh_id <- id + 1;
  TVar id

let rec substitute substitution = function
  | TInt -> TInt
  | TBool -> TBool
  | TVar id as original ->
      (match Ids.find_opt id substitution with
       | None -> original
       | Some replacement -> substitute substitution replacement)
  | TPair (left, right) ->
      TPair (substitute substitution left, substitute substitution right)
  | TArrow (left, right) ->
      TArrow (substitute substitution left, substitute substitution right)

let normalize state ty = substitute state.substitution ty

let substitute_scheme state scheme =
  let substitution =
    Set.fold (fun id subst -> Ids.remove id subst)
      scheme.quantified state.substitution
  in
  { scheme with body = substitute substitution scheme.body }

let normalize_environment state environment =
  Names.map (substitute_scheme state) environment

let generalize state environment ty =
  let body = normalize state ty in
  let environment = normalize_environment state environment in
  { body;
    quantified = Set.diff (free_type body) (free_environment environment) }

let instantiate state scheme =
  let replacements =
    Set.fold
      (fun id replacements -> Ids.add id (fresh state) replacements)
      scheme.quantified Ids.empty
  in
  (* Sostituzione simultanea: i nuovi identificatori sono sempre distinti
     da quelli gia' esistenti, anche nelle istantanee storiche. *)
  substitute replacements scheme.body

exception Inference_error of diagnostic

let reject span origin kind =
  raise (Inference_error { span; origin; kind })

let unify state span origin expected actual =
  (* Si riportano i tipi completi del vincolo originario, normalizzati al
     momento dell'errore, anche se il conflitto e' in un loro sottotipo. *)
  let fail recursive =
    let left, right =
      render_types (normalize state expected) (normalize state actual)
    in
    let kind =
      if recursive then Recursive_type (left, right)
      else Type_mismatch (left, right)
    in
    reject span origin kind
  in
  let bind id ty =
    if Set.mem id (free_type ty) then fail true;
    state.substitution <- Ids.add id ty state.substitution
  in
  let rec solve left right =
    let left = normalize state left in
    let right = normalize state right in
    match left, right with
    | TInt, TInt | TBool, TBool -> ()
    | TVar first, TVar second when first = second -> ()
    | TVar id, ty -> bind id ty
    | ty, TVar id -> bind id ty
    | TPair (a, b), TPair (c, d)
    | TArrow (a, b), TArrow (c, d) ->
        solve a c;
        solve b d
    | _ -> fail false
  in
  solve expected actual

let monomorphic body = { quantified = Set.empty; body }

let rec infer state environment (expression : expr) =
  match expression.node with
  | Int _ -> TInt
  | Bool _ -> TBool
  | Var name ->
      (match Names.find_opt name environment with
       | None ->
           reject expression.span Variable_lookup (Unknown_variable name)
       | Some scheme ->
           instantiate state (substitute_scheme state scheme))
  | Fun (parameter, body) ->
      let parameter_type = fresh state in
      let body_environment =
        Names.add parameter (monomorphic parameter_type) environment
      in
      let body_type = infer state body_environment body in
      TArrow (normalize state parameter_type, normalize state body_type)
  | Apply (fn, argument) ->
      let function_type = infer state environment fn in
      let argument_type = infer state environment argument in
      let result_type = fresh state in
      unify state expression.span Application
        function_type (TArrow (argument_type, result_type));
      normalize state result_type
  | Pair (left, right) ->
      let left_type = infer state environment left in
      let right_type = infer state environment right in
      TPair (normalize state left_type, normalize state right_type)
  | If (condition, yes, no) ->
      let condition_type = infer state environment condition in
      unify state expression.span If_condition TBool condition_type;
      let yes_type = infer state environment yes in
      let no_type = infer state environment no in
      unify state expression.span If_branches yes_type no_type;
      normalize state yes_type
  | Let (name, value, body) ->
      let value_type = infer state environment value in
      let scheme = generalize state environment value_type in
      let body_environment =
        Names.add name scheme (normalize_environment state environment)
      in
      infer state body_environment body

let visible_bindings session =
  Names.bindings session.environment
  |> List.map (fun (name, scheme) -> name, render_scheme scheme)

let report session outcome =
  { outcome; bindings = visible_bindings session }

let execute session (command : command) =
  match command.action with
  | Undo ->
      (match session.history with
       | [] ->
           let diagnostic =
             { span = command.span; origin = Undo_history; kind = Empty_history }
           in
           session, report session (Failed diagnostic)
       | entry :: history ->
           let updated =
             { session with
               environment = entry.previous_environment;
               history }
           in
           updated, report updated (Undone entry.name))
  | Declare _ | Query _ ->
      let state = { substitution = Ids.empty; fresh_id = session.next } in
      try
        let expression =
          match command.action with
          | Declare (_, expression) | Query expression -> expression
          | Undo -> assert false
        in
        let inferred = infer state session.environment expression in
        let scheme = generalize state session.environment inferred in
        let text = render_scheme scheme in
        (match command.action with
         | Declare (name, _) ->
             let entry =
               { name; previous_environment = session.environment }
             in
             let updated =
               { environment = Names.add name scheme session.environment;
                 history = entry :: session.history;
                 next = state.fresh_id }
             in
             updated, report updated (Declared (name, text))
         | Query _ ->
             (* Le variabili create dalla query non vengono pubblicate. *)
             session, report session (Queried text)
         | Undo -> assert false)
      with Inference_error diagnostic ->
        session, report session (Failed diagnostic)

let run commands =
  let rec loop session accumulated = function
    | [] -> List.rev accumulated
    | command :: remaining ->
        let updated, result = execute session command in
        loop updated (result :: accumulated) remaining
  in
  loop (empty ()) [] commands

let string_of_origin = function
  | Variable_lookup -> "ricerca variabile"
  | Application -> "applicazione"
  | If_condition -> "condizione di if"
  | If_branches -> "rami di if"
  | Undo_history -> "cronologia undo"

let string_of_diagnostic (diagnostic : diagnostic) =
  let message =
    match diagnostic.kind with
    | Unknown_variable name -> "variabile sconosciuta: " ^ name
    | Type_mismatch (left, right) ->
        "tipi incompatibili: " ^ left ^ " e " ^ right
    | Recursive_type (left, right) ->
        "tipo ricorsivo implicito: " ^ left ^ " e " ^ right
    | Empty_history -> "nessuna dichiarazione da annullare"
  in
  Printf.sprintf "[%d,%d) %s: %s"
    diagnostic.span.start_pos diagnostic.span.end_pos
    (string_of_origin diagnostic.origin) message

let string_of_report report =
  let result =
    match report.outcome with
    | Declared (name, schema) -> "Declare " ^ name ^ " : " ^ schema
    | Queried schema -> "Query : " ^ schema
    | Undone name -> "Undo : " ^ name
    | Failed diagnostic -> "Errore " ^ string_of_diagnostic diagnostic
  in
  let bindings =
    List.map (fun (name, schema) -> name ^ " : " ^ schema) report.bindings
  in
  result ^ "\nGlobali: [" ^ String.concat "; " bindings ^ "]"
