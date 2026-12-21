module Id_set = Set.Make (String)
module Env = Map.Make (String)

type formula =
  | Atom of string
  | False
  | And of formula * formula
  | Imp of formula * formula

type binding = { formula : formula; global : bool }

exception Invalid of string

let fail path reason = raise (Invalid (path ^ ": " ^ reason))

let object_fields path = function
  | `Assoc fields ->
      let _ = List.fold_left (fun seen (key, _) ->
        if Id_set.mem key seen then
          fail path ("chiave duplicata: " ^ key);
        Id_set.add key seen) Id_set.empty fields in
      fields
  | _ -> fail path "atteso un oggetto JSON"

let field path fields key =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> fail path ("campo mancante: " ^ key)

let string_field path fields key =
  match field path fields key with
  | `String value -> value
  | _ -> fail path ("il campo " ^ key ^ " deve essere una stringa")

let is_start = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let is_continue = function
  | '0' .. '9' | '\'' -> true
  | c -> is_start c

let parse_formula path text =
  let length = String.length text in
  let pos = ref 0 in
  let error reason =
    fail path (Printf.sprintf "formula non valida alla posizione %d: %s"
                 !pos reason)
  in
  let rec spaces () =
    if !pos < length then
      match text.[!pos] with
      | ' ' | '\t' | '\n' | '\r' -> incr pos; spaces ()
      | _ -> ()
  in
  let consume token =
    spaces ();
    let n = String.length token in
    if !pos + n <= length && String.sub text !pos n = token then
      (pos := !pos + n; true)
    else false
  in
  let rec implication () =
    let left = conjunction () in
    if consume "->" then Imp (left, implication ()) else left
  and conjunction () =
    let first = primary () in
    let rec rest left =
      if consume "&" then
        let right = primary () in
        rest (And (left, right))
      else left
    in
    rest first
  and primary () =
    spaces ();
    if consume "(" then (
      let inner = implication () in
      if not (consume ")") then error "attesa ')'";
      inner
    ) else if !pos < length && is_start text.[!pos] then (
      let start = !pos in
      incr pos;
      while !pos < length && is_continue text.[!pos] do incr pos done;
      let name = String.sub text start (!pos - start) in
      if name = "false" then False else Atom name
    ) else error "atteso un atomo, false o '('"
  in
  let result = implication () in
  spaces ();
  if !pos <> length then error "caratteri inattesi dopo la formula";
  result

let formula_to_string formula =
  let rec render context formula =
    let precedence, text = match formula with
      | Atom name -> 3, name
      | False -> 3, "false"
      | And (left, right) ->
          2, render 2 left ^ " & " ^ render 3 right
      | Imp (left, right) ->
          1, render 2 left ^ " -> " ^ render 1 right
    in
    if precedence < context then "(" ^ text ^ ")" else text
  in
  render 0 formula

let check document =
  try
    let root = object_fields "$" document in
    let globals_json = field "$" root "globals" in
    let globals = object_fields "$.globals" globals_json in
    let env = List.fold_left (fun env (id, value) ->
      let path = "$.globals[" ^ Yojson.Basic.to_string (`String id) ^ "]" in
      let text = match value with
        | `String text -> text
        | _ -> fail path "la formula deve essere una stringa"
      in
      let formula = parse_formula path text in
      Env.add id { formula; global = true } env) Env.empty globals in
    let proof = field "$" root "proof" in
    let rec infer env path node =
      let fields = object_fields path node in
      let rule = string_field path fields "rule" in
      let child name =
        infer env (path ^ "." ^ name) (field path fields name)
      in
      let formula_field name =
        parse_formula path (string_field path fields name)
      in
      match rule with
      | "hyp" ->
          let id = string_field path fields "id" in
          (match Env.find_opt id env with
           | None -> fail path ("ipotesi non attiva: " ^ id)
           | Some binding ->
               binding.formula,
               (if binding.global then Id_set.singleton id else Id_set.empty))
      | "and_intro" ->
          let left, used_left = child "left" in
          let right, used_right = child "right" in
          And (left, right), Id_set.union used_left used_right
      | "and_left" ->
          let formula, used = child "proof" in
          (match formula with
           | And (left, _) -> left, used
           | _ -> fail path "and_left richiede una congiunzione")
      | "and_right" ->
          let formula, used = child "proof" in
          (match formula with
           | And (_, right) -> right, used
           | _ -> fail path "and_right richiede una congiunzione")
      | "imp_intro" ->
          let id = string_field path fields "id" in
          if Env.mem id env then
            fail path ("identificatore già attivo: " ^ id);
          let assumption = formula_field "assumption" in
          let body = field path fields "body" in
          let local_env =
            Env.add id { formula = assumption; global = false } env
          in
          let conclusion, used = infer local_env (path ^ ".body") body in
          Imp (assumption, conclusion), used
      | "imp_elim" ->
          let fn, used_fn = child "fn" in
          let arg, used_arg = child "arg" in
          (match fn with
           | Imp (domain, codomain) ->
               if domain <> arg then
                 fail path ("antecedente incompatibile: atteso " ^
                   formula_to_string domain ^ ", ottenuto " ^
                   formula_to_string arg);
               codomain, Id_set.union used_fn used_arg
           | _ -> fail path "imp_elim richiede che fn concluda un'implicazione")
      | "false_elim" ->
          let premise, used = child "proof" in
          let target = formula_field "target" in
          if premise <> False then
            fail path "false_elim richiede una derivazione di false";
          target, used
      | _ -> fail path ("regola sconosciuta: " ^ rule)
    in
    let conclusion, used = infer env "$.proof" proof in
    Ok (`Assoc [
      "conclusion", `String (formula_to_string conclusion);
      "used_globals", `List (List.map (fun id -> `String id) (Id_set.elements used))
    ])
  with Invalid message -> Error message
