open Syntax

type assignment = (string * bool) list
type choice = { id : int; feature : string; value : bool }
type evidence = Constraint of string | Choice of choice
type explanation = evidence list
type t = { model : model; names : string list; universe : assignment list }

let create model =
  let names = List.map (fun (f : feature) -> f.name) model.features in
  let rec enumerate = function
    | [] -> [[]]
    | name :: rest ->
        let tails = enumerate rest in
        List.map (fun a -> (name, false) :: a) tails @
        List.map (fun a -> (name, true) :: a) tails in
  { model; names; universe = enumerate names }

let feature_names t = t.names
let model_evidence t =
  List.map (fun (r : rule) -> Constraint r.label) t.model.constraints
let choice_evidence choices = List.map (fun c -> Choice c) choices

let rec eval assignment = function
  | Name (n, _) -> List.assoc n assignment
  | Bool b -> b
  | Not e -> not (eval assignment e)
  | And (a,b) -> eval assignment a && eval assignment b
  | Or (a,b) -> eval assignment a || eval assignment b
  | Imp (a,b) -> not (eval assignment a) || eval assignment b

let solutions t evidence =
  let expressions = List.map (function
    | Constraint label ->
        let r = List.find (fun (r : rule) -> r.label = label) t.model.constraints in
        r.expression
    | Choice c ->
        let e = Name (c.feature, { line = 1; column = 1 }) in
        if c.value then e else Not e) evidence in
  List.filter (fun a -> List.for_all (eval a) expressions) t.universe

(* La proprietà è monotona: un elemento conservato resta necessario anche
   dopo ulteriori rimozioni. Un solo passaggio produce quindi un insieme
   minimale per inclusione. *)
let minimize property evidence =
  let rec loop kept = function
    | [] -> kept
    | item :: rest ->
        if property (kept @ rest) then loop kept rest
        else loop (kept @ [item]) rest in
  loop [] evidence

let minimal_conflict t evidence =
  let property es = solutions t es = [] in
  if not (property evidence) then invalid_arg "minimal_conflict: insieme compatibile";
  minimize property evidence

let explain t evidence name value =
  let property es =
    not (List.exists (fun a -> List.assoc name a <> value) (solutions t es)) in
  if not (property evidence) then invalid_arg "explain: valore non implicato";
  minimize property evidence

let proposed t assignments =
  let score a = List.fold_left (fun total (d : preference) ->
    total + if List.assoc d.feature a = d.value then 1 else 0)
    0 t.model.defaults in
  (* assignments proviene dall'enumerazione lessicografica false < true.
     A parità di punteggio si conserva il primo elemento. *)
  let best = List.fold_left (fun best a ->
    match best with
    | None -> Some (a, score a)
    | Some (_, s) when score a > s -> Some (a, score a)
    | _ -> best) None assignments in
  Option.map fst best
