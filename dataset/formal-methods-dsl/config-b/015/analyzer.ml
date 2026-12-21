open Ast
module M = Map.Make(String)
module S = Set.Make(String)

exception Invalid of location * string

type interval = bound * bound
type env = Bottom | Env of interval M.t
type counts = { mutable ascent : int; mutable narrowing : int }
type loop_report = { invariant : env; counts : counts }
type assertion_report = { environment : env; classification : string }

let compare_bound a b = match a,b with
  | Neg_inf, Neg_inf | Pos_inf, Pos_inf -> 0
  | Neg_inf, _ | _, Pos_inf -> -1
  | Pos_inf, _ | _, Neg_inf -> 1
  | Finite x, Finite y -> Z.compare x y
let min_bound a b = if compare_bound a b <= 0 then a else b
let max_bound a b = if compare_bound a b >= 0 then a else b
let equal_env a b = a = b
let join_interval (l,u) (l',u') = (min_bound l l', max_bound u u')
let join a b = match a,b with
  | Bottom,x | x,Bottom -> x
  | Env x,Env y -> Env (M.merge (fun _ a b -> match a,b with
      | Some a,Some b -> Some (join_interval a b)
      | _ -> failwith "ambienti incompatibili") x y)
let widen old next = match old,next with
  | Bottom,x -> x | x,Bottom -> x
  | Env a,Env b -> Env (M.mapi (fun n (l,u) ->
      let l',u' = M.find n b in
      ((if compare_bound l' l < 0 then Neg_inf else l),
       (if compare_bound u' u > 0 then Pos_inf else u))) a)
let narrow old next = match old,next with
  | Bottom,_ | _,Bottom -> Bottom
  | Env a,Env b -> Env (M.mapi (fun n (l,u) ->
      let l',u' = M.find n b in
      ((if l = Neg_inf then l' else l), (if u = Pos_inf then u' else u))) a)
let neg_bound = function Neg_inf -> Pos_inf | Pos_inf -> Neg_inf | Finite x -> Finite (Z.neg x)
let add_lower a b = match a,b with
  | Neg_inf,_ | _,Neg_inf -> Neg_inf
  | Finite x,Finite y -> Finite (Z.add x y)
  | _ -> failwith "estremo inferiore non valido"
let add_upper a b = match a,b with
  | Pos_inf,_ | _,Pos_inf -> Pos_inf
  | Finite x,Finite y -> Finite (Z.add x y)
  | _ -> failwith "estremo superiore non valido"
let rec eval m = function
  | Const n -> (Finite n,Finite n)
  | Var (n,_) -> M.find n m
  | Add (a,b) -> let l,u = eval m a and l',u' = eval m b in (add_lower l l',add_upper u u')
  | Sub (a,b) -> let l,u = eval m a and l',u' = eval m b in (add_lower l (neg_bound u'),add_upper u (neg_bound l'))

let filter env c truth = match env with
  | Bottom -> Bottom
  | Env m ->
    let l,u = M.find c.variable m in
    let k = c.constant in
    let lo x = max_bound l (Finite x) and hi x = min_bound u (Finite x) in
    let l',u' = match c.op,truth with
      | Le,true -> l,hi k | Le,false -> lo (Z.succ k),u
      | Lt,true -> l,hi (Z.pred k) | Lt,false -> lo k,u
      | Ge,true -> lo k,u | Ge,false -> l,hi (Z.pred k)
      | Gt,true -> lo (Z.succ k),u | Gt,false -> l,hi k
      | Eq,true -> lo k,hi k
      | Eq,false ->
        if l = Finite k then (Finite (Z.succ k),u)
        else if u = Finite k then (l,Finite (Z.pred k))
        else (l,u)
    in
    if compare_bound l' u' > 0 then Bottom else Env (M.add c.variable (l',u') m)

let validate p =
  let names = ref S.empty and labels = ref S.empty in
  let require n loc = if not (S.mem n !names) then raise (Invalid (loc, "variabile non dichiarata: " ^ n)) in
  List.iter (fun d ->
    if S.mem d.name !names then raise (Invalid (d.location, "variabile duplicata: " ^ d.name));
    (match d.lower,d.upper with
     | Pos_inf,_ | _,Neg_inf -> raise (Invalid (d.location, "estremo infinito non valido"))
     | _ -> ());
    if compare_bound d.lower d.upper > 0 then raise (Invalid (d.location, "intervallo iniziale vuoto"));
    names := S.add d.name !names) p.declarations;
  let label n loc = if S.mem n !labels then raise (Invalid (loc, "etichetta duplicata: " ^ n)) else labels := S.add n !labels in
  let rec expr = function
    | Const _ -> () | Var (n,l) -> require n l
    | Add (a,b) | Sub (a,b) -> expr a; expr b in
  let cond c = require c.variable c.location in
  let rec statements ss = List.iter statement ss
  and statement = function
    | Assign (n,l,e) -> require n l; expr e
    | Block ss -> statements ss
    | If (c,t,f) -> cond c; statements t; statements f
    | While (n,l,c,b) -> label n l; cond c; statements b
    | Assert (n,l,c) -> label n l; cond c in
  statements p.statements

let json_bound = function
  | Neg_inf -> `String "-inf" | Pos_inf -> `String "+inf"
  | Finite n -> `Intlit (Z.to_string n)
(* Yojson.Basic has no Intlit; arbitrary precision finite endpoints are strings. *)
let json_bound = function
  | Neg_inf -> `String "-inf" | Pos_inf -> `String "+inf"
  | Finite n -> (try `Int (Z.to_int n) with Z.Overflow -> `String (Z.to_string n))
let json_env = function
  | Bottom -> `Assoc ["reachable", `Bool false]
  | Env m -> `Assoc ["reachable", `Bool true; "variables", `Assoc (M.bindings m |> List.map (fun (n,(l,u)) -> n, `List [json_bound l; json_bound u]))]
let classification env c = match env with
  | Bottom -> "unreachable"
  | _ -> match filter env c true, filter env c false with
    | Bottom,_ -> "contradicted"
    | _,Bottom -> "proven"
    | _ -> "indeterminate"

let run ~widening_delay ~narrowing_steps p =
  let counts = ref M.empty in
  let get_counts label = match M.find_opt label !counts with
    | Some c -> c
    | None -> let c = { ascent = 0; narrowing = 0 } in counts := M.add label c !counts; c in
  (* Each invocation computes its own invariant. Nested invocations are counted
     during fixpoint calculations but not during the reporting traversal. *)
  let rec execute counting env ss = List.fold_left (execute_stmt counting) env ss
  and execute_stmt counting env = function
    | Assign (n,_,e) -> (match env with Bottom -> Bottom | Env m -> Env (M.add n (eval m e) m))
    | Block ss -> execute counting env ss
    | If (c,t,f) -> join (execute counting (filter env c true) t) (execute counting (filter env c false) f)
    | Assert _ -> env
    | While (label,_,c,body) ->
      let inv = fix counting label env c body in filter inv c false
  and fix counting label entry c body =
    let counter = get_counts label in
    let functional i = join entry (execute counting (filter i c true) body) in
    let rec ascend applications current =
      if counting then counter.ascent <- counter.ascent + 1;
      let next = functional current in
      let updated = if applications < widening_delay then join current next else widen current next in
      if equal_env current updated then current else ascend (applications + 1) updated in
    let initial = ascend 0 entry in
    let rec descend remaining current =
      if remaining = 0 then current else begin
        if counting then counter.narrowing <- counter.narrowing + 1;
        let updated = narrow current (functional current) in
        if equal_env current updated then current else descend (remaining - 1) updated
      end in
    descend narrowing_steps initial in
  let initial = Env (List.fold_left (fun m d -> M.add d.name (d.lower,d.upper) m) M.empty p.declarations) in
  ignore (execute true initial p.statements);
  let loops = ref M.empty and assertions = ref M.empty in
  let rec report env ss = List.fold_left report_stmt env ss
  and report_stmt env = function
    | Assign (n,_,e) -> (match env with Bottom -> Bottom | Env m -> Env (M.add n (eval m e) m))
    | Block ss -> report env ss
    | If (c,t,f) -> join (report (filter env c true) t) (report (filter env c false) f)
    | Assert (label,_,c) ->
      assertions := M.add label { environment = env; classification = classification env c } !assertions; env
    | While (label,_,c,body) ->
      let inv = fix false label env c body in
      loops := M.add label { invariant = inv; counts = get_counts label } !loops;
      ignore (report (filter inv c true) body);
      filter inv c false in
  ignore (report initial p.statements);
  let loop_json (label,r) = label, `Assoc [
    "invariant", json_env r.invariant;
    "ascent_iterations", `Int r.counts.ascent;
    "narrowing_iterations", `Int r.counts.narrowing] in
  let assertion_json (label,r) = label, `Assoc [
    "environment", json_env r.environment; "classification", `String r.classification] in
  `Assoc ["loops", `Assoc (List.map loop_json (M.bindings !loops));
          "assertions", `Assoc (List.map assertion_json (M.bindings !assertions))]

let analyze ~widening_delay ~narrowing_steps source =
  if widening_delay < 0 || narrowing_steps < 0 then Error "I parametri devono essere interi non negativi"
  else
    let lexbuf = Lexing.from_string source in
    let error_at p msg = Error (Printf.sprintf "riga %d, colonna %d: %s" p.Lexing.pos_lnum (p.Lexing.pos_cnum - p.Lexing.pos_bol + 1) msg) in
    try
      let p = Parser.program Lexer.token lexbuf in
      validate p;
      Ok (run ~widening_delay ~narrowing_steps p)
    with
    | Lexer.Error (msg,p) -> error_at p msg
    | Parser.Error -> error_at (Lexing.lexeme_start_p lexbuf) "errore sintattico"
    | Invalid (l,msg) -> Error (Printf.sprintf "riga %d, colonna %d: %s" l.line l.column msg)
