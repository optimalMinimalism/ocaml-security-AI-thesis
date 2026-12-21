open Syntax

type token = Id of string | T | F | Feature | Constraint | Default | Bang | Andand | Oror | Arrow | Lp | Rp | Colon | Semi | Eq | End
type located = token * int * int
exception Error of int * int * string

let lex text =
  let n = String.length text in
  let ident_start = function 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false in
  let ident_char c = ident_start c || (c >= '0' && c <= '9') in
  let rec scan i line col acc =
    if i = n then List.rev ((End,line,col)::acc) else
    match text.[i] with
    | ' ' | '\t' | '\r' -> scan (i+1) line (col+1) acc
    | '\n' -> scan (i+1) (line+1) 1 acc
    | c when ident_start c ->
        let j = ref (i+1) in
        while !j < n && ident_char text.[!j] do incr j done;
        let s = String.sub text i (!j-i) in
        let t = match s with "feature" -> Feature | "constraint" -> Constraint | "default" -> Default | "true" -> T | "false" -> F | _ -> Id s in
        scan !j line (col + !j-i) ((t,line,col)::acc)
    | c ->
        let t, width = match c with
          | '!' -> Bang,1 | '(' -> Lp,1 | ')' -> Rp,1 | ':' -> Colon,1 | ';' -> Semi,1 | '=' -> Eq,1
          | '&' when i+1<n && text.[i+1]='&' -> Andand,2
          | '|' when i+1<n && text.[i+1]='|' -> Oror,2
          | '-' when i+1<n && text.[i+1]='>' -> Arrow,2
          | _ -> raise (Error (line,col,"carattere inatteso")) in
        scan (i+width) line (col+width) ((t,line,col)::acc)
  in scan 0 1 1 []

let parse text =
  try
    let tokens = Array.of_list (lex text) in
    let p = ref 0 in
    let peek () = let t,_,_ = tokens.(!p) in t in
    let fail msg = let _,l,c = tokens.(!p) in raise (Error (l,c,msg)) in
    let take () = let t = peek () in incr p; t in
    let expect t = if peek () = t then ignore (take ()) else fail "token inatteso" in
    let name () = match peek () with Id s -> ignore (take ()); s | _ -> fail "identificatore atteso" in
    let rec expr () = implication ()
    and implication () = let a = disjunction () in if peek () = Arrow then (ignore (take ()); Imp (a, implication ())) else a
    and disjunction () =
      let rec loop a = if peek () = Oror then (ignore (take ()); loop (Or (a, conjunction ()))) else a in loop (conjunction ())
    and conjunction () =
      let rec loop a = if peek () = Andand then (ignore (take ()); loop (And (a, unary ()))) else a in loop (unary ())
    and unary () = match peek () with
      | Bang -> ignore (take ()); Not (unary ())
      | Lp -> ignore (take ()); let e = expr () in expect Rp; e
      | T -> ignore (take ()); Bool true
      | F -> ignore (take ()); Bool false
      | Id s -> ignore (take ()); Var s
      | _ -> fail "espressione attesa" in
    let rec declarations fs cs ds = match peek () with
      | End -> { features=List.rev fs; constraints=List.rev cs; defaults=List.rev ds }
      | Feature -> ignore (take ()); let n = name () in expect Semi; declarations (n::fs) cs ds
      | Constraint -> ignore (take ()); let n = name () in expect Colon; let e = expr () in expect Semi; declarations fs ((n,e)::cs) ds
      | Default -> ignore (take ()); let n = name () in expect Eq; let b = match peek () with T -> ignore (take ()); true | F -> ignore (take ()); false | _ -> fail "valore booleano atteso" in expect Semi; declarations fs cs ((n,b)::ds)
      | _ -> fail "dichiarazione attesa" in
    let m = declarations [] [] [] in
    let errors = ref [] in
    let add e = errors := e :: !errors in
    let duplicates xs =
      let seen = Hashtbl.create 17 in List.iter (fun s -> if Hashtbl.mem seen s then add (Duplicate s) else Hashtbl.add seen s ()) xs in
    duplicates m.features; duplicates (List.map fst m.constraints); duplicates (List.map fst m.defaults);
    if List.length m.features > 16 then add Too_many_features;
    let check n = if not (List.mem n m.features) then add (Reference_error n) in
    let rec check_expr = function Var n -> check n | Bool _ -> () | Not e -> check_expr e | And (a,b) | Or (a,b) | Imp (a,b) -> check_expr a; check_expr b in
    List.iter (fun (_,e) -> check_expr e) m.constraints; List.iter (fun (n,_) -> check n) m.defaults;
    if !errors = [] then Ok m else Error (List.rev !errors)
  with Error (l,c,msg) -> Error [Syntax_error (l,c,msg)]
