open Ast
open Domain
exception Invalid of loc * string
let error location message = raise (Invalid(location,message))
let format_error l message = Printf.sprintf "riga %d, colonna %d: %s" l.line l.column message

let validate (declarations, statements) =
  let names = ref M.empty and labels = ref M.empty in
  List.iter (fun (d:declaration) ->
    if M.mem d.name !names then error d.location ("variabile duplicata: " ^ d.name);
    if not (valid (d.lower,d.upper)) then error d.location "intervallo iniziale non valido";
    names := M.add d.name () !names) declarations;
  let variable x l = if not (M.mem x !names) then error l ("variabile non dichiarata: " ^ x) in
  let label x l =
    if M.mem x !labels then error l ("etichetta duplicata: " ^ x);
    labels := M.add x () !labels in
  let rec expression = function
    | Int _ -> ()
    | Var(x,l) -> variable x l
    | Add(a,b) | Sub(a,b) -> expression a; expression b in
  let condition c = variable c.variable c.location in
  let rec sequence ss = List.iter statement ss
  and statement = function
    | Assign(x,l,e) -> variable x l; expression e
    | Block ss -> sequence ss
    | If(c,t,f) -> condition c; sequence t; sequence f
    | While(x,l,c,b) -> label x l; condition c; sequence b
    | Assert(x,l,c) -> label x l; condition c in
  sequence statements

let analyze ~widening_delay ~narrowing_steps source =
  if widening_delay < 0 || narrowing_steps < 0 then
    Error "widening_delay e narrowing_steps devono essere non negativi"
  else
    let lexbuf = Lexing.from_string source in
    try
      let ((declarations,statements) as program) = Parser.program Lexer.token lexbuf in
      validate program;
      let initial = Env (List.fold_left (fun m (d:declaration) -> M.add d.name (d.lower,d.upper) m) M.empty declarations) in
      let counts = ref M.empty in
      let bump label phase =
        let a,n = match M.find_opt label !counts with Some p -> p | None -> 0,0 in
        counts := M.add label (if phase then a+1,n else a,n+1) !counts in
      (* Every evaluation of a body solves its nested loops anew. Only the
         initial analysis contributes to counters; the report pass is read-only. *)
      let rec sequence counting env ss = List.fold_left (statement counting) env ss
      and statement counting env = function
        | Assign(x,_,e) -> assign env x e
        | Block ss -> sequence counting env ss
        | Assert _ -> env
        | If(c,t,f) -> join (sequence counting (filter env c true) t)
                            (sequence counting (filter env c false) f)
        | While(label,_,c,body) -> filter (solve counting label env c body) c false
      and solve counting label entry condition body =
        let functional phase invariant =
          if counting then bump label phase;
          join entry (sequence counting (filter invariant condition true) body) in
        let rec ascend applications invariant =
          let candidate = functional true invariant in
          let next = if applications < widening_delay then join invariant candidate else widen invariant candidate in
          if equal invariant next then invariant else ascend (applications+1) next in
        let rec descend remaining invariant =
          if remaining=0 then invariant
          else
            let next = narrow invariant (functional false invariant) in
            if equal invariant next then invariant else descend (remaining-1) next in
        descend narrowing_steps (ascend 0 entry)
      in
      ignore (sequence true initial statements);
      let loops = ref M.empty and assertions = ref M.empty in
      let rec report_sequence env ss = List.fold_left report_statement env ss
      and report_statement env = function
        | Assign(x,_,e) -> assign env x e
        | Block ss -> report_sequence env ss
        | If(c,t,f) -> join (report_sequence (filter env c true) t)
                            (report_sequence (filter env c false) f)
        | While(label,_,c,body) ->
            let invariant = solve false label env c body in
            let a,n = match M.find_opt label !counts with Some p -> p | None -> 0,0 in
            loops := M.add label (`Assoc [
              "invariant",json invariant;
              "ascending_iterations",`Int a;
              "narrowing_iterations",`Int n]) !loops;
            ignore (report_sequence (filter invariant c true) body);
            filter invariant c false
        | Assert(label,_,c) ->
            let classification = match env with
              | Bottom -> "irraggiungibile"
              | Env _ ->
                  if equal (filter env c false) Bottom then "dimostrata"
                  else if equal (filter env c true) Bottom then "contraddetta"
                  else "indeterminata" in
            assertions := M.add label (`Assoc ["environment",json env;
              "classification",`String classification]) !assertions;
            env
      in
      ignore (report_sequence initial statements);
      Ok (`Assoc ["loops",`Assoc (M.bindings !loops);
                  "assertions",`Assoc (M.bindings !assertions)])
    with
    | Lexer.Error(l,m) | Invalid(l,m) -> Error (format_error l m)
    | Parser.Error -> Error (format_error (Ast.loc (Lexing.lexeme_start_p lexbuf)) "errore sintattico")
