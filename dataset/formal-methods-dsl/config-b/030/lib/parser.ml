open Syntax

type kind =
  | Feature | Constraint | Default | True | False
  | Ident of string
  | Bang | Amp | Bar | Arrow | Lparen | Rparen | Colon | Semi | Equal | Eof

type token = { kind : kind; at : position }
exception Parse_error of diagnostic

let fail at message =
  raise (Parse_error { position = Some at; name = None; message })

let letter = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let ident_char c = letter c || (c >= '0' && c <= '9')

let keyword = function
  | "feature" -> Feature
  | "constraint" -> Constraint
  | "default" -> Default
  | "true" -> True
  | "false" -> False
  | s -> Ident s

let lex text =
  let length = String.length text in
  let i = ref 0 and line = ref 1 and column = ref 1 in
  let tokens = ref [] in
  let advance n = i := !i + n; column := !column + n in
  let emit kind at n =
    advance n;
    tokens := { kind; at } :: !tokens
  in
  while !i < length do
    let at = { line = !line; column = !column } in
    match text.[!i] with
    | ' ' | '\t' | '\012' -> advance 1
    | '\n' -> incr i; incr line; column := 1
    | '\r' ->
        incr i;
        if !i < length && text.[!i] = '\n' then incr i;
        incr line;
        column := 1
    | '(' -> emit Lparen at 1
    | ')' -> emit Rparen at 1
    | ':' -> emit Colon at 1
    | ';' -> emit Semi at 1
    | '=' -> emit Equal at 1
    | '!' -> emit Bang at 1
    | '&' when !i + 1 < length && text.[!i + 1] = '&' -> emit Amp at 2
    | '|' when !i + 1 < length && text.[!i + 1] = '|' -> emit Bar at 2
    | '-' when !i + 1 < length && text.[!i + 1] = '>' -> emit Arrow at 2
    | c when letter c ->
        let start = !i in
        while !i < length && ident_char text.[!i] do advance 1 done;
        let word = String.sub text start (!i - start) in
        tokens := { kind = keyword word; at } :: !tokens
    | c -> fail at (Printf.sprintf "Carattere non valido: %C" c)
  done;
  Array.of_list
    (List.rev ({ kind = Eof; at = { line = !line; column = !column } } :: !tokens))

let parse text =
  try
    let tokens = lex text in
    let cursor = ref 0 in
    let peek () = tokens.(!cursor) in
    let take () = let t = peek () in incr cursor; t in
    let expect expected description =
      let t = peek () in
      if t.kind = expected then ignore (take ())
      else fail t.at ("Atteso " ^ description)
    in
    let identifier () =
      let t = take () in
      match t.kind with
      | Ident name -> name, t.at
      | _ -> fail t.at "Atteso un identificatore"
    in
    let rec implication () =
      let lhs = disjunction () in
      if (peek ()).kind = Arrow then begin
        ignore (take ());
        let rhs = implication () in
        Implies (lhs, rhs)
      end else lhs
    and disjunction () =
      let rec loop lhs =
        if (peek ()).kind = Bar then begin
          ignore (take ());
          let rhs = conjunction () in
          loop (Or (lhs, rhs))
        end else lhs
      in
      loop (conjunction ())
    and conjunction () =
      let rec loop lhs =
        if (peek ()).kind = Amp then begin
          ignore (take ());
          let rhs = unary () in
          loop (And (lhs, rhs))
        end else lhs
      in
      loop (unary ())
    and unary () =
      let t = take () in
      match t.kind with
      | Bang -> Not (unary ())
      | True -> Bool true
      | False -> Bool false
      | Ident name -> Var (name, t.at)
      | Lparen ->
          let e = implication () in
          expect Rparen "')'";
          e
      | _ -> fail t.at "Attesa un'espressione"
    in
    let features = ref [] and constraints = ref [] and defaults = ref [] in
    while (peek ()).kind <> Eof do
      let t = take () in
      match t.kind with
      | Feature ->
          let name, at = identifier () in
          expect Semi "';'";
          features := ({ name; at } : feature) :: !features
      | Constraint ->
          let label, at = identifier () in
          expect Colon "':'";
          let expression = implication () in
          expect Semi "';'";
          constraints := ({ label; at; expression } : constraint_decl) :: !constraints
      | Default ->
          let name, at = identifier () in
          expect Equal "'='";
          let value_token = take () in
          let value = match value_token.kind with
            | True -> true
            | False -> false
            | _ -> fail value_token.at "Atteso true oppure false"
          in
          expect Semi "';'";
          defaults := ({ name; at; value } : default_decl) :: !defaults
      | _ -> fail t.at "Attesa una dichiarazione feature, constraint o default"
    done;
    Ok { features = List.rev !features;
         constraints = List.rev !constraints;
         defaults = List.rev !defaults }
  with Parse_error diagnostic -> Error [diagnostic]
