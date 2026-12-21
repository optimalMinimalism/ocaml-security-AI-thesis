type formula = Atom of string | False | And of formula * formula | Imp of formula * formula

module Strings = Set.Make (String)

exception Error of string

let fail path message = raise (Error (path ^ ": " ^ message))

let parse_formula path text =
  let length = String.length text in
  let pos = ref 0 in
  let whitespace = function ' ' | '\t' | '\r' | '\n' -> true | _ -> false in
  let skip () = while !pos < length && whitespace text.[!pos] do incr pos done in
  let starts_ident = function 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false in
  let continues_ident c = starts_ident c || match c with '0'..'9' | '\'' -> true | _ -> false in
  let rec implication () =
    let left = conjunction () in
    skip ();
    if !pos + 1 < length && text.[!pos] = '-' && text.[!pos + 1] = '>' then
      (pos := !pos + 2; Imp (left, implication ()))
    else left
  and conjunction () =
    let first = primary () in
    let rec loop left =
      skip ();
      if !pos < length && text.[!pos] = '&' then
        (incr pos; loop (And (left, primary ())))
      else left
    in loop first
  and primary () =
    skip ();
    if !pos >= length then fail path "formula incompleta";
    if text.[!pos] = '(' then begin
      incr pos;
      let value = implication () in
      skip ();
      if !pos >= length || text.[!pos] <> ')' then fail path "parentesi chiusa mancante";
      incr pos;
      value
    end else if starts_ident text.[!pos] then begin
      let start = !pos in
      incr pos;
      while !pos < length && continues_ident text.[!pos] do incr pos done;
      let name = String.sub text start (!pos - start) in
      if name = "false" then False else Atom name
    end else fail path (Printf.sprintf "carattere inatteso nella formula alla posizione %d" !pos)
  in
  let result = implication () in
  skip ();
  if !pos <> length then fail path (Printf.sprintf "testo inatteso nella formula alla posizione %d" !pos);
  result

let rec render = function
  | Atom name -> name
  | False -> "false"
  | And (left, right) -> "(" ^ render left ^ " & " ^ render right ^ ")"
  | Imp (left, right) -> "(" ^ render left ^ " -> " ^ render right ^ ")"

let object_fields path = function
  | `Assoc fields ->
      let rec check seen = function
        | [] -> ()
        | (key, _) :: rest ->
            if Strings.mem key seen then fail path ("chiave duplicata: " ^ key);
            check (Strings.add key seen) rest
      in
      check Strings.empty fields;
      fields
  | _ -> fail path "atteso un oggetto"

let field path fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail path ("campo mancante: " ^ name)

let string_field path fields name =
  match field path fields name with
  | `String value -> value
  | _ -> fail path ("il campo " ^ name ^ " deve essere una stringa")

let check json =
  try
    let root = object_fields "$" json in
    let globals = object_fields "$.globals" (field "$" root "globals") in
    let env = List.map (fun (id, value) ->
      let formula = match value with
        | `String text -> parse_formula ("$.globals." ^ id) text
        | _ -> fail ("$.globals." ^ id) "attesa una formula testuale"
      in (id, (formula, true))) globals in
    let rec verify path env node =
      let fields = object_fields path node in
      let rule = string_field path fields "rule" in
      let child name = verify (path ^ "." ^ name) env (field path fields name) in
      match rule with
      | "hyp" ->
          let id = string_field path fields "id" in
          (match List.assoc_opt id env with
           | None -> fail path ("ipotesi non definita: " ^ id)
           | Some (formula, global) -> formula, (if global then Strings.singleton id else Strings.empty))
      | "and_intro" ->
          let left, used_left = child "left" in
          let right, used_right = child "right" in
          And (left, right), Strings.union used_left used_right
      | "and_left" | "and_right" ->
          let value, used = child "proof" in
          (match value with
           | And (left, right) -> (if rule = "and_left" then left else right), used
           | _ -> fail path "la premessa deve concludere una congiunzione")
      | "imp_intro" ->
          let id = string_field path fields "id" in
          let assumption = parse_formula path (string_field path fields "assumption") in
          if List.mem_assoc id env then fail path ("identificatore già attivo: " ^ id);
          let body = field path fields "body" in
          let conclusion, used = verify (path ^ ".body") ((id, (assumption, false)) :: env) body in
          Imp (assumption, conclusion), used
      | "imp_elim" ->
          let fn, used_fn = child "fn" in
          let arg, used_arg = child "arg" in
          (match fn with
           | Imp (premise, conclusion) when premise = arg -> conclusion, Strings.union used_fn used_arg
           | Imp _ -> fail path "l'argomento non coincide con l'antecedente"
           | _ -> fail path "la premessa fn deve concludere un'implicazione")
      | "false_elim" ->
          let value, used = child "proof" in
          let target = parse_formula path (string_field path fields "target") in
          if value <> False then fail path "la premessa deve concludere false";
          target, used
      | _ -> fail path ("regola sconosciuta: " ^ rule)
    in
    let conclusion, used = verify "$.proof" env (field "$" root "proof") in
    Ok (`Assoc ["conclusion", `String (render conclusion); "used_globals", `List (List.map (fun id -> `String id) (Strings.elements used))])
  with Error message -> Error message
