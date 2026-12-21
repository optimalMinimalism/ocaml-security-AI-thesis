open Ast
module D = Domain
module M = Domain.M
module S = Set.Make (String)

let validate (declarations, statements) =
  let variables = List.fold_left (fun seen ((x, p), _, _) ->
    if S.mem x seen then error p ("variabile duplicata: " ^ x);
    S.add x seen) S.empty declarations in
  let labels = ref S.empty in
  let variable (x, p) =
    if not (S.mem x variables) then
      error p ("variabile non dichiarata: " ^ x) in
  let label (x, p) =
    if S.mem x !labels then error p ("etichetta duplicata: " ^ x);
    labels := S.add x !labels in
  let rec expression = function
    | Const _ -> ()
    | Var x -> variable x
    | Add (a, b) | Sub (a, b) -> expression a; expression b
    | Neg e -> expression e in
  let condition (x, _, _) = variable x in
  let rec statement = function
    | Assign (x, e) -> variable x; expression e
    | Block ss -> List.iter statement ss
    | If (c, t, f) ->
        condition c; List.iter statement t; List.iter statement f
    | While (l, c, body) ->
        label l; condition c; List.iter statement body
    | Assert (l, c) -> label l; condition c in
  List.iter statement statements

let initial declarations =
  let env, empty = List.fold_left (fun (env, empty) ((x, _), lo, hi) ->
    M.add x (lo, hi) env, empty || not (D.valid (lo, hi)))
      (M.empty, false) declarations in
  if empty then D.Bottom else D.Env env

type counts = { ascending : int; narrowing : int }

let analyze ~widening_delay ~narrowing_steps source =
  if widening_delay < 0 || narrowing_steps < 0 then
    Error "widening_delay e narrowing_steps devono essere non negativi"
  else
    let lexbuf = Lexing.from_string source in
    try
      let ((declarations, statements) as program) =
        Parser.program Lexer.token lexbuf in
      validate program;
      let invariants = ref M.empty in
      let counters = ref M.empty in
      let tick label phase =
        let old = match M.find_opt label !counters with
          | Some c -> c
          | None -> { ascending = 0; narrowing = 0 } in
        let next = if phase then
            { old with ascending = old.ascending + 1 }
          else { old with narrowing = old.narrowing + 1 } in
        counters := M.add label next !counters in
      (* Every invocation is a fresh analysis at its actual entry state.
         The final body analysis materializes nested invariants at the
         stabilized parent invariant. It is part of analysis, not reporting. *)
      let rec sequence state ss = List.fold_left statement state ss
      and statement state = function
        | Assign (x, e) -> D.assign state x e
        | Block ss -> sequence state ss
        | Assert _ -> state
        | If (c, t, f) ->
            let a = sequence (D.filter state c true) t in
            let b = sequence (D.filter state c false) f in
            D.join a b
        | While ((label, _), c, body) ->
            let functional phase invariant =
              tick label phase;
              let back = sequence (D.filter invariant c true) body in
              D.join state back in
            let rec ascend applications invariant =
              let image = functional true invariant in
              let next =
                if applications < widening_delay then D.join invariant image
                else D.widen invariant image in
              if D.equal invariant next then invariant
              else ascend (applications + 1) next in
            let rec descend remaining invariant =
              if remaining = 0 then invariant
              else
                let image = functional false invariant in
                let next = D.narrow invariant image in
                if D.equal invariant next then invariant
                else descend (remaining - 1) next in
            let invariant = descend narrowing_steps (ascend 0 state) in
            invariants := M.add label invariant !invariants;
            (* A last changed narrowing step may leave nested annotations
               stale; reanalyze only the body at the final invariant. *)
            ignore (sequence (D.filter invariant c true) body);
            D.filter invariant c false in
      let entry = initial declarations in
      ignore (sequence entry statements);
      (* Pure report traversal: no functional applications, no widening,
         and no provisional assertion classifications. *)
      let assertions = ref M.empty in
      let rec report_sequence state ss =
        List.fold_left report_statement state ss
      and report_statement state = function
        | Assign (x, e) -> D.assign state x e
        | Block ss -> report_sequence state ss
        | Assert ((label, _), c) ->
            let item = `Assoc [
              "label", `String label;
              "environment", D.to_json state;
              "classification", `String (D.classify state c)] in
            assertions := M.add label item !assertions;
            state
        | If (c, t, f) ->
            let a = report_sequence (D.filter state c true) t in
            let b = report_sequence (D.filter state c false) f in
            D.join a b
        | While ((label, _), c, body) ->
            let invariant = M.find label !invariants in
            ignore (report_sequence (D.filter invariant c true) body);
            D.filter invariant c false in
      ignore (report_sequence entry statements);
      let loops = M.bindings !invariants |> List.map (fun (label, invariant) ->
        let count = M.find label !counters in
        `Assoc [
          "label", `String label;
          "invariant", D.to_json invariant;
          "ascending_iterations", `Int count.ascending;
          "narrowing_iterations", `Int count.narrowing]) in
      let assertions = M.bindings !assertions |> List.map snd in
      Ok (`Assoc ["loops", `List loops; "assertions", `List assertions])
    with
    | Ast.Error (p, message) ->
        Error (Printf.sprintf "riga %d, colonna %d: %s"
          p.line p.column message)
    | Parser.Error ->
        let p = Ast.location (Lexing.lexeme_start_p lexbuf) in
        Error (Printf.sprintf "riga %d, colonna %d: errore sintattico"
          p.line p.column)
