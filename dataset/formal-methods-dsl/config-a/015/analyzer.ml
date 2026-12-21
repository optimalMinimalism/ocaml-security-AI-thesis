open Ast
module M = Map.Make(String)
module S = Set.Make(String)
type interval = bound * bound
type env = Bottom | Env of interval M.t
type counts = { mutable ascent : int; mutable narrowing : int }
exception Invalid of string
let error (line,col) msg = raise (Invalid (Printf.sprintf "riga %d, colonna %d: %s" line col msg))
let cmp a b = match a,b with
| Neg_inf,Neg_inf | Pos_inf,Pos_inf -> 0
| Neg_inf,_ | _,Pos_inf -> -1
| Pos_inf,_ | _,Neg_inf -> 1
| Finite x,Finite y -> Z.compare x y
let minb a b = if cmp a b <= 0 then a else b
let maxb a b = if cmp a b >= 0 then a else b
let neg = function Neg_inf -> Pos_inf | Pos_inf -> Neg_inf | Finite x -> Finite (Z.neg x)
let add a b = match a,b with
| Finite x,Finite y -> Finite (Z.add x y)
| Neg_inf,_ | _,Neg_inf -> Neg_inf
| Pos_inf,_ | _,Pos_inf -> Pos_inf
let join a b = match a,b with
| Bottom,x | x,Bottom -> x
| Env x,Env y -> Env (M.merge (fun _ a b -> match a,b with Some (l,h),Some (l',h') -> Some (minb l l',maxb h h') | _ -> assert false) x y)
let equal a b = a = b
let widen a b = match a,b with
| Bottom,x -> x | x,Bottom -> x
| Env x,Env y -> Env (M.merge (fun _ a b -> match a,b with Some (l,h),Some (l',h') -> Some ((if cmp l' l < 0 then Neg_inf else l),(if cmp h' h > 0 then Pos_inf else h)) | _ -> assert false) x y)
let narrow a b = match a,b with
| Bottom,_ -> Bottom | x,Bottom -> x
| Env x,Env y -> Env (M.merge (fun _ a b -> match a,b with Some (l,h),Some (l',h') -> Some ((if l=Neg_inf then l' else l),(if h=Pos_inf then h' else h)) | _ -> assert false) x y)
let rec eval m = function
| Const n -> (Finite n,Finite n)
| Var (x,_) -> M.find x m
| Add (a,b) -> let l,h = eval m a and l',h' = eval m b in (add l l',add h h')
| Sub (a,b) -> let l,h = eval m a and l',h' = eval m b in (add l (neg h'),add h (neg l'))
let filter env (x,_,op,k) truth = match env with
| Bottom -> Bottom
| Env m ->
  let l,h = M.find x m in
  let kf = Finite k and prev = Finite (Z.pred k) and next = Finite (Z.succ k) in
  let l',h' = match op,truth with
  | Le,true | Gt,false -> l,minb h kf
  | Lt,true | Ge,false -> l,minb h prev
  | Ge,true | Lt,false -> maxb l kf,h
  | Gt,true | Le,false -> maxb l next,h
  | Eq,true -> maxb l kf,minb h kf
  | Eq,false -> if l=kf && h=kf then Pos_inf,Neg_inf else if l=kf then next,h else if h=kf then l,prev else l,h
  in if cmp l' h' > 0 then Bottom else Env (M.add x (l',h') m)
let validate (decls,stmts) =
 let vars = ref S.empty and labels = ref S.empty in
 List.iter (fun (x,p,l,h) -> if S.mem x !vars then error p ("variabile duplicata: " ^ x); if cmp l h > 0 || l=Pos_inf || h=Neg_inf then error p "intervallo non valido"; vars := S.add x !vars) decls;
 let var x p = if not (S.mem x !vars) then error p ("variabile non dichiarata: " ^ x) in
 let label x p = if S.mem x !labels then error p ("etichetta duplicata: " ^ x) else labels := S.add x !labels in
 let rec expr = function Const _ -> () | Var (x,p) -> var x p | Add (a,b) | Sub (a,b) -> expr a; expr b in
 let cond (x,p,_,_) = var x p in
 let rec stmt = function
 | Assign (x,p,e) -> var x p; expr e
 | Block ss -> List.iter stmt ss
 | If (c,a,b) -> cond c; stmt a; stmt b
 | While (l,p,c,b) -> label l p; cond c; stmt b
 | Assert (l,p,c) -> label l p; cond c
 in List.iter stmt stmts
let json_bound = function Neg_inf -> `String "-inf" | Pos_inf -> `String "+inf" | Finite n -> `String (Z.to_string n)
let json_env = function Bottom -> `Assoc [("reachable",`Bool false)] | Env m -> `Assoc [("reachable",`Bool true);("variables",`Assoc (M.bindings m |> List.map (fun (x,(l,h)) -> x, `List [json_bound l;json_bound h])))]
let analyze ~widening_delay ~narrowing_steps source =
 try
  if widening_delay < 0 || narrowing_steps < 0 then raise (Invalid "i parametri devono essere non negativi");
  let lexbuf = Lexing.from_string source in
  let program = try Parser.program Lexer.token lexbuf with
   | Lexer.Error (s,l,c) -> error (l,c) s
   | Parser.Error -> let p = Lexing.lexeme_start_p lexbuf in error (p.pos_lnum,p.pos_cnum-p.pos_bol+1) "errore sintattico" in
  validate program;
  let decls,stmts = program in
  let initial = Env (List.fold_left (fun m (x,_,l,h) -> M.add x (l,h) m) M.empty decls) in
  let counters = ref M.empty and loops = ref M.empty and assertions = ref M.empty in
  let count label phase = let c = match M.find_opt label !counters with Some c -> c | None -> let c = {ascent=0;narrowing=0} in counters := M.add label c !counters; c in if phase then c.ascent <- c.ascent+1 else c.narrowing <- c.narrowing+1 in
  let rec transfer collect counting env stmt = match stmt with
  | Assign (x,_,e) -> (match env with Bottom -> Bottom | Env m -> Env (M.add x (eval m e) m))
  | Block ss -> List.fold_left (transfer collect counting) env ss
  | If (c,a,b) -> join (transfer collect counting (filter env c true) a) (transfer collect counting (filter env c false) b)
  | Assert (label,_,c) ->
      if collect then (let status = match env with Bottom -> "unreachable" | _ -> if filter env c true = Bottom then "contradicted" else if filter env c false = Bottom then "proved" else "unknown" in assertions := M.add label (env,status) !assertions); env
  | While (label,_,c,body) ->
      let f i = join env (transfer false counting (filter i c true) body) in
      let rec ascend i n =
        if counting then count label true;
        let next = f i in
        let next = if n < widening_delay then join i next else widen i next in
        if equal i next then i else ascend next (n+1)
      in
      let rec descend i n = if n = narrowing_steps then i else (
        if counting then count label false;
        let next = narrow i (f i) in
        if equal i next then i else descend next (n+1)) in
      let invariant = descend (ascend env 0) 0 in
      if collect then (loops := M.add label invariant !loops; ignore (transfer true false (filter invariant c true) body));
      filter invariant c false
  in
  ignore (List.fold_left (transfer false true) initial stmts);
  ignore (List.fold_left (transfer true false) initial stmts);
  let loop_json = M.bindings !loops |> List.map (fun (label,env) -> let c = match M.find_opt label !counters with Some c -> c | None -> {ascent=0;narrowing=0} in label,`Assoc [("invariant",json_env env);("ascent_iterations",`Int c.ascent);("narrowing_iterations",`Int c.narrowing)]) in
  let assertion_json = M.bindings !assertions |> List.map (fun (label,(env,status)) -> label,`Assoc [("environment",json_env env);("classification",`String status)]) in
  Ok (`Assoc [("loops",`Assoc loop_json);("assertions",`Assoc assertion_json)])
 with Invalid s -> Error s
