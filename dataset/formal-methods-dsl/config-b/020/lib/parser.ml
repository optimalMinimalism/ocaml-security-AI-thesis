open Syntax

type token = Id of string | Bang | Amp | Bar | Arrow | Lpar | Rpar | Colon | Semi | Eq | End
type located = token * position
exception Parse_error of position * string

let lex text =
  let n = String.length text in
  let ident_start = function 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false in
  let ident_char c = ident_start c || (c >= '0' && c <= '9') in
  let rec loop i line col acc =
    let p = { line; column = col } in
    if i = n then List.rev ((End,p)::acc) else
    match text.[i] with
    | ' ' | '\t' | '\r' -> loop (i+1) line (col+1) acc
    | '\n' -> loop (i+1) (line+1) 1 acc
    | c when ident_start c ->
        let j = ref (i+1) in
        while !j < n && ident_char text.[!j] do incr j done;
        loop !j line (col + !j-i) ((Id (String.sub text i (!j-i)),p)::acc)
    | c ->
        let single t = loop (i+1) line (col+1) ((t,p)::acc) in
        let pair expected t =
          if i+1 < n && text.[i+1] = expected then loop (i+2) line (col+2) ((t,p)::acc)
          else raise (Parse_error (p,"unexpected character")) in
        match c with
        | '!' -> single Bang | '(' -> single Lpar | ')' -> single Rpar
        | ':' -> single Colon | ';' -> single Semi | '=' -> single Eq
        | '&' -> pair '&' Amp | '|' -> pair '|' Bar | '-' -> pair '>' Arrow
        | _ -> raise (Parse_error (p,"unexpected character"))
  in loop 0 1 1 []

let parse text =
  try
    let ts = Array.of_list (lex text) in
    let index = ref 0 in
    let peek () = fst ts.(!index) in
    let pos () = snd ts.(!index) in
    let take () = let t = peek () in incr index; t in
    let expect t = if peek () = t then ignore (take ()) else raise (Parse_error (pos (),"unexpected token")) in
    let name () = match peek () with
      | Id s when s <> "true" && s <> "false" && s <> "feature" && s <> "constraint" && s <> "default" -> ignore (take ()); s
      | _ -> raise (Parse_error (pos (),"expected identifier")) in
    let rec expr () = implication ()
    and implication () = let a = disjunction () in if peek () = Arrow then (ignore (take ()); Imp (a, implication ())) else a
    and disjunction () =
      let rec more a = if peek () = Bar then (ignore (take ()); more (Or (a,conjunction ()))) else a in more (conjunction ())
    and conjunction () =
      let rec more a = if peek () = Amp then (ignore (take ()); more (And (a,unary ()))) else a in more (unary ())
    and unary () = match peek () with
      | Bang -> ignore (take ()); Not (unary ())
      | Lpar -> ignore (take ()); let e = expr () in expect Rpar; e
      | Id "true" -> ignore (take ()); Bool true
      | Id "false" -> ignore (take ()); Bool false
      | Id _ -> Var (name ())
      | _ -> raise (Parse_error (pos (),"expected expression")) in
    let features = ref [] and constraints = ref [] and defaults = ref [] in
    let rec declarations () = match peek () with
      | End -> ()
      | Id "feature" -> ignore (take ()); let n = name () in expect Semi; features := n :: !features; declarations ()
      | Id "constraint" -> ignore (take ()); let n = name () in expect Colon; let e = expr () in expect Semi; constraints := (n,e) :: !constraints; declarations ()
      | Id "default" -> ignore (take ()); let n = name () in expect Eq;
          let b = match take () with Id "true" -> true | Id "false" -> false | _ -> raise (Parse_error (snd ts.(!index-1),"expected boolean")) in
          expect Semi; defaults := (n,b) :: !defaults; declarations ()
      | _ -> raise (Parse_error (pos (),"expected declaration")) in
    declarations ();
    let m = { features = List.rev !features; constraints = List.rev !constraints; defaults = List.rev !defaults } in
    let errors = ref [] in
    let add e = errors := e :: !errors in
    let duplicates xs make =
      let seen = Hashtbl.create 17 in List.iter (fun x -> if Hashtbl.mem seen x then add (make x) else Hashtbl.add seen x ()) xs in
    duplicates m.features (fun x -> Duplicate_feature x);
    duplicates (List.map fst m.constraints) (fun x -> Duplicate_constraint x);
    duplicates (List.map fst m.defaults) (fun x -> Duplicate_default x);
    if List.length m.features > 16 then add Too_many_features;
    let check n = if not (List.mem n m.features) then add (Reference_error n) in
    let rec refs = function Var n -> check n | Bool _ -> () | Not e -> refs e | And (a,b) | Or (a,b) | Imp (a,b) -> refs a; refs b in
    List.iter (fun (_,e) -> refs e) m.constraints; List.iter (fun (n,_) -> check n) m.defaults;
    if !errors = [] then Ok m else Error (List.rev !errors)
  with Parse_error (p,msg) -> Error [Syntax_error (p,msg)]
