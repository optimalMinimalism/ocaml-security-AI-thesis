open Syntax

type assignment = bool array
type choice = { id : int; name : string; value : bool }
type item = Constraint of string | Choice of choice

type t = {
  names : string array;
  index : (string, int) Hashtbl.t;
  constraints : (string * expr) list;
  defaults : (int * bool) list;
  universe : assignment list;
}

let create (model : model) =
  let errors = ref [] in
  let report at name message =
    errors := { position = Some at; name = Some name; message } :: !errors
  in
  let names_seen = Hashtbl.create 17 in
  List.iter (fun (f : feature) ->
    if Hashtbl.mem names_seen f.name then
      report f.at f.name "Caratteristica dichiarata piu' volte"
    else Hashtbl.add names_seen f.name ()) model.features;
  let labels_seen = Hashtbl.create 17 in
  List.iter (fun (c : constraint_decl) ->
    if Hashtbl.mem labels_seen c.label then
      report c.at c.label "Etichetta dichiarata piu' volte"
    else Hashtbl.add labels_seen c.label ()) model.constraints;
  let check_reference name at =
    if not (Hashtbl.mem names_seen name) then
      report at name "Caratteristica non dichiarata"
  in
  let rec check_expr = function
    | Var (name, at) -> check_reference name at
    | Bool _ -> ()
    | Not e -> check_expr e
    | And (a, b) | Or (a, b) | Implies (a, b) ->
        check_expr a; check_expr b
  in
  List.iter (fun (c : constraint_decl) -> check_expr c.expression) model.constraints;
  let defaults_seen = Hashtbl.create 17 in
  List.iter (fun (d : default_decl) ->
    check_reference d.name d.at;
    if Hashtbl.mem defaults_seen d.name then
      report d.at d.name "Preferenza predefinita duplicata"
    else Hashtbl.add defaults_seen d.name ()) model.defaults;
  if List.length model.features > 16 then
    errors := { position = None; name = None;
                message = "Sono supportate al massimo 16 caratteristiche" } :: !errors;
  if !errors <> [] then Error (List.rev !errors)
  else
    let names = Array.of_list (List.map (fun (f : feature) -> f.name) model.features) in
    let n = Array.length names in
    let index = Hashtbl.create (n + 1) in
    Array.iteri (fun i name -> Hashtbl.add index name i) names;
    let universe = List.init (1 lsl n) (fun mask ->
      Array.init n (fun i -> mask land (1 lsl (n - 1 - i)) <> 0))
    in
    let constraints = List.map (fun (c : constraint_decl) -> c.label, c.expression)
        model.constraints in
    let defaults = List.map (fun (d : default_decl) ->
      Hashtbl.find index d.name, d.value) model.defaults in
    Ok { names; index; constraints; defaults; universe }

let feature_names t = Array.to_list t.names
let has_feature t name = Hashtbl.mem t.index name
let constraint_items t = List.map (fun (label, _) -> Constraint label) t.constraints
let value t assignment name = assignment.(Hashtbl.find t.index name)
let bindings t assignment =
  Array.to_list (Array.mapi (fun i name -> name, assignment.(i)) t.names)

let rec eval t assignment = function
  | Var (name, _) -> value t assignment name
  | Bool b -> b
  | Not e -> not (eval t assignment e)
  | And (a, b) -> eval t assignment a && eval t assignment b
  | Or (a, b) -> eval t assignment a || eval t assignment b
  | Implies (a, b) -> not (eval t assignment a) || eval t assignment b

let predicate t = function
  | Constraint label ->
      let expression =
        match List.assoc_opt label t.constraints with
        | Some e -> e
        | None -> invalid_arg ("Vincolo sconosciuto: " ^ label)
      in
      fun assignment -> eval t assignment expression
  | Choice c ->
      let i = match Hashtbl.find_opt t.index c.name with
        | Some i -> i
        | None -> invalid_arg ("Caratteristica sconosciuta: " ^ c.name)
      in
      fun assignment -> assignment.(i) = c.value

let accepts predicates assignment =
  List.for_all (fun predicate -> predicate assignment) predicates

let models t items =
  let predicates = List.map (predicate t) items in
  List.filter (accepts predicates) t.universe

let minimal_unsat t items ~opposite =
  let extra = match opposite with
    | None -> (fun _ -> true)
    | Some (name, b) ->
        let i = match Hashtbl.find_opt t.index name with
          | Some i -> i
          | None -> invalid_arg ("Caratteristica sconosciuta: " ^ name)
        in
        fun assignment -> assignment.(i) = b
  in
  let unsat items =
    let predicates = List.map (predicate t) items in
    not (List.exists (fun assignment ->
      extra assignment && accepts predicates assignment) t.universe)
  in
  if not (unsat items) then invalid_arg "minimal_unsat: insieme compatibile";
  let rec shrink kept = function
    | [] -> kept
    | item :: rest ->
        if unsat (kept @ rest) then shrink kept rest
        else shrink (kept @ [item]) rest
  in
  shrink [] items

let best t assignments =
  let score assignment =
    List.fold_left (fun total (i, b) ->
      if assignment.(i) = b then total + 1 else total) 0 t.defaults
  in
  let lex_less a b =
    let rec loop i =
      if i = Array.length a then false
      else if a.(i) = b.(i) then loop (i + 1)
      else not a.(i)
    in
    loop 0
  in
  match assignments with
  | [] -> invalid_arg "best: nessuna configurazione"
  | first :: rest ->
      fst (List.fold_left (fun (current, current_score) candidate ->
        let candidate_score = score candidate in
        if candidate_score > current_score ||
           (candidate_score = current_score && lex_less candidate current)
        then candidate, candidate_score
        else current, current_score) (first, score first) rest)
