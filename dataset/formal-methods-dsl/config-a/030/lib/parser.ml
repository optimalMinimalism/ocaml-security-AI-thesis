open Syntax

type kind =
  | Id of string | Feature | Constraint | Default | True | False
  | Bang | Andand | Oror | Arrow | Lpar | Rpar | Colon | Semi | Equal | Eof

type token = { kind : kind; pos : position }
exception Parse_error of position * string

let lex text =
  let length = String.length text in
  let letter = function
    | 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false in
  let digit = function '0'..'9' -> true | _ -> false in
  let keyword = function
    | "feature" -> Feature | "constraint" -> Constraint
    | "default" -> Default | "true" -> True | "false" -> False
    | x -> Id x in
  let rec scan i line column acc =
    let pos = { line; column } in
    if i = length then List.rev ({ kind = Eof; pos } :: acc)
    else
      let emit kind count =
        scan (i + count) line (column + count) ({ kind; pos } :: acc) in
      match text.[i] with
      | ' ' | '\t' | '\r' -> scan (i + 1) line (column + 1) acc
      | '\n' -> scan (i + 1) (line + 1) 1 acc
      | '(' -> emit Lpar 1 | ')' -> emit Rpar 1
      | ':' -> emit Colon 1 | ';' -> emit Semi 1
      | '=' -> emit Equal 1 | '!' -> emit Bang 1
      | '&' when i + 1 < length && text.[i + 1] = '&' -> emit Andand 2
      | '|' when i + 1 < length && text.[i + 1] = '|' -> emit Oror 2
      | '-' when i + 1 < length && text.[i + 1] = '>' -> emit Arrow 2
      | c when letter c ->
          let j = ref (i + 1) in
          while !j < length && (letter text.[!j] || digit text.[!j]) do
            incr j
          done;
          emit (keyword (String.sub text i (!j - i))) (!j - i)
      | c -> raise (Parse_error (pos, Printf.sprintf "Carattere inatteso: %C" c))
  in
  Array.of_list (scan 0 1 1 [])

let validate (model : model) =
  let errors = ref [] in
  let add e = errors := e :: !errors in
  let names = Hashtbl.create 17 and labels = Hashtbl.create 17
  and defaults = Hashtbl.create 17 in
  List.iter (fun (f : feature) ->
    if Hashtbl.mem names f.name then add (Duplicate_feature (f.name, f.position))
    else Hashtbl.add names f.name ()) model.features;
  if List.length model.features > 16 then
    add (Too_many_features (List.length model.features));
  let check name pos =
    if not (Hashtbl.mem names name) then add (Unknown_feature (name, pos)) in
  let rec expression = function
    | Name (name, pos) -> check name pos
    | Bool _ -> ()
    | Not e -> expression e
    | And (a,b) | Or (a,b) | Imp (a,b) -> expression a; expression b in
  List.iter (fun (r : rule) ->
    if Hashtbl.mem labels r.label then
      add (Duplicate_constraint (r.label, r.position))
    else Hashtbl.add labels r.label ();
    expression r.expression) model.constraints;
  List.iter (fun (d : preference) ->
    check d.feature d.position;
    if Hashtbl.mem defaults d.feature then
      add (Duplicate_default (d.feature, d.position))
    else Hashtbl.add defaults d.feature ()) model.defaults;
  List.rev !errors

let parse text =
  try
    let tokens = lex text and cursor = ref 0 in
    let peek () = tokens.(!cursor) in
    let take () = let t = peek () in incr cursor; t in
    let fail message = raise (Parse_error ((peek ()).pos, message)) in
    let expect kind message =
      if (peek ()).kind = kind then ignore (take ()) else fail message in
    let identifier () = match take () with
      | { kind = Id name; pos } -> name, pos
      | t -> raise (Parse_error (t.pos, "Identificatore atteso")) in
    let rec implication () =
      let left = disjunction () in
      if (peek ()).kind = Arrow then
        (ignore (take ()); Imp (left, implication ()))
      else left
    and disjunction () =
      let rec loop left =
        if (peek ()).kind = Oror then
          (ignore (take ()); let right = conjunction () in loop (Or (left, right)))
        else left in
      loop (conjunction ())
    and conjunction () =
      let rec loop left =
        if (peek ()).kind = Andand then
          (ignore (take ()); let right = unary () in loop (And (left, right)))
        else left in
      loop (unary ())
    and unary () = match take () with
      | { kind = Id n; pos } -> Name (n, pos)
      | { kind = True; _ } -> Bool true
      | { kind = False; _ } -> Bool false
      | { kind = Bang; _ } -> Not (unary ())
      | { kind = Lpar; _ } ->
          let e = implication () in expect Rpar "Parentesi ')' attesa"; e
      | t -> raise (Parse_error (t.pos, "Espressione attesa")) in
    let rec declarations features constraints defaults =
      match (peek ()).kind with
      | Eof -> { features = List.rev features;
                 constraints = List.rev constraints; defaults = List.rev defaults }
      | Feature ->
          ignore (take ()); let name, position = identifier () in
          expect Semi "';' atteso";
          declarations ({ name; position } :: features) constraints defaults
      | Constraint ->
          ignore (take ()); let label, position = identifier () in
          expect Colon "':' atteso";
          let expression = implication () in
          expect Semi "';' atteso";
          declarations features ({ label; expression; position } :: constraints) defaults
      | Default ->
          ignore (take ()); let feature, position = identifier () in
          expect Equal "'=' atteso";
          let value = match take () with
            | { kind = True; _ } -> true
            | { kind = False; _ } -> false
            | t -> raise (Parse_error (t.pos, "Booleano atteso")) in
          expect Semi "';' atteso";
          declarations features constraints ({ feature; value; position } :: defaults)
      | _ -> fail "Dichiarazione attesa" in
    let model = declarations [] [] [] in
    match validate model with [] -> Ok model | errors -> Error errors
  with Parse_error (pos, message) -> Error [Syntax_error (pos, message)]
