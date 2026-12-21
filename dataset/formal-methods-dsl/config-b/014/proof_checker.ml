module String_map = Map.Make (String)
module String_set = Set.Make (String)

type formula = Atom of string | False | And of formula * formula | Imp of formula * formula

type binding = { formula : formula; global : bool }

type token = Ident of string | TFalse | TAnd | TImp | LParen | RParen | End

exception Error of string * string
exception Formula_error of string

let fail path message = raise (Error (path, message))

let tokenize s =
  let n = String.length s in
  let is_start = function
    | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
    | _ -> false
  in
  let is_continue c =
    is_start c || match c with '0' .. '9' | '\'' -> true | _ -> false
  in
  let rec scan i acc =
    if i = n then List.rev (End :: acc)
    else match s.[i] with
    | ' ' | '\t' | '\r' | '\n' -> scan (i + 1) acc
    | '&' -> scan (i + 1) (TAnd :: acc)
    | '(' -> scan (i + 1) (LParen :: acc)
    | ')' -> scan (i + 1) (RParen :: acc)
    | '-' when i + 1 < n && s.[i + 1] = '>' -> scan (i + 2) (TImp :: acc)
    | c when is_start c ->
        let j = ref (i + 1) in
        while !j < n && is_continue s.[!j] do incr j done;
        let word = String.sub s i (!j - i) in
        scan !j ((if word = "false" then TFalse else Ident word) :: acc)
    | c -> raise (Formula_error (Printf.sprintf "carattere inatteso %C alla posizione %d" c i))
  in
  scan 0 []

let parse_formula s =
  let tokens = ref (tokenize s) in
  let peek () = match !tokens with t :: _ -> t | [] -> End in
  let take () = match !tokens with t :: rest -> tokens := rest; t | [] -> End in
  let rec implication () =
    let lhs = conjunction () in
    match peek () with
    | TImp -> ignore (take ()); Imp (lhs, implication ())
    | _ -> lhs
  and conjunction () =
    let rec loop lhs =
      match peek () with
      | TAnd -> ignore (take ()); loop (And (lhs, atom ()))
      | _ -> lhs
    in
    loop (atom ())
  and atom () =
    match take () with
    | Ident name -> Atom name
    | TFalse -> False
    | LParen ->
        let f = implication () in
        (match take () with RParen -> f | _ -> raise (Formula_error "parentesi chiusa attesa"))
    | _ -> raise (Formula_error "formula atomica attesa")
  in
  let f = implication () in
  (match peek () with End -> f | _ -> raise (Formula_error "token inatteso dopo la formula"))

let formula_string f =
  let rec render context = function
    | Atom s -> s
    | False -> "false"
    | And (a, b) ->
        let text = render 2 a ^ " & " ^ render 3 b in
        if context > 2 then "(" ^ text ^ ")" else text
    | Imp (a, b) ->
        let text = render 2 a ^ " -> " ^ render 1 b in
        if context > 1 then "(" ^ text ^ ")" else text
  in
  render 0 f

let object_fields path = function
  | `Assoc fields ->
      let rec check seen = function
        | [] -> fields
        | (key, _) :: rest ->
            if String_set.mem key seen then fail path ("chiave duplicata: " ^ key)
            else check (String_set.add key seen) rest
      in
      check String_set.empty fields
  | _ -> fail path "oggetto JSON atteso"

let field path fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail path ("campo mancante: " ^ name)

let string_field path fields name =
  match field path fields name with
  | `String value -> value
  | _ -> fail path ("il campo " ^ name ^ " deve essere una stringa")

let formula_field path fields name =
  let text = string_field path fields name in
  try parse_formula text with Formula_error message ->
    fail path ("formula non valida nel campo " ^ name ^ ": " ^ message)

let rec verify env path json =
  let fields = object_fields path json in
  let rule = string_field path fields "rule" in
  let child name = field path fields name in
  let visit name = verify env (path ^ "." ^ name) (child name) in
  match rule with
  | "hyp" ->
      let id = string_field path fields "id" in
      (match String_map.find_opt id env with
       | None -> fail path ("ipotesi non definita: " ^ id)
       | Some binding ->
           (binding.formula, if binding.global then String_set.singleton id else String_set.empty))
  | "and_intro" ->
      let left, used_left = visit "left" in
      let right, used_right = visit "right" in
      (And (left, right), String_set.union used_left used_right)
  | "and_left" ->
      let f, used = visit "proof" in
      (match f with And (left, _) -> (left, used) | _ -> fail path "and_left richiede una congiunzione")
  | "and_right" ->
      let f, used = visit "proof" in
      (match f with And (_, right) -> (right, used) | _ -> fail path "and_right richiede una congiunzione")
  | "imp_intro" ->
      let id = string_field path fields "id" in
      if String_map.mem id env then fail path ("identificatore già attivo: " ^ id);
      let assumption = formula_field path fields "assumption" in
      let local_env = String_map.add id { formula = assumption; global = false } env in
      let conclusion, used = verify local_env (path ^ ".body") (child "body") in
      (Imp (assumption, conclusion), used)
  | "imp_elim" ->
      let fn, used_fn = visit "fn" in
      let arg, used_arg = visit "arg" in
      (match fn with
       | Imp (premise, conclusion) when premise = arg ->
           (conclusion, String_set.union used_fn used_arg)
       | Imp _ -> fail path "l'argomento non coincide con la premessa dell'implicazione"
       | _ -> fail path "imp_elim richiede un'implicazione in fn")
  | "false_elim" ->
      let f, used = visit "proof" in
      if f <> False then fail path "false_elim richiede una derivazione di false";
      let target = formula_field path fields "target" in
      (target, used)
  | _ -> fail path ("regola sconosciuta: " ^ rule)

let check json =
  try
    let document = object_fields "$" json in
    let globals = object_fields "$.globals" (field "$" document "globals") in
    let env = List.fold_left (fun env (id, value) ->
      let text = match value with
        | `String text -> text
        | _ -> fail "$.globals" ("la formula globale " ^ id ^ " deve essere una stringa")
      in
      let formula = try parse_formula text with Formula_error message ->
        fail "$.globals" ("formula globale " ^ id ^ " non valida: " ^ message)
      in
      String_map.add id { formula; global = true } env
    ) String_map.empty globals in
    let conclusion, used = verify env "$.proof" (field "$" document "proof") in
    Ok (`Assoc [
      ("conclusion", `String (formula_string conclusion));
      ("used_globals", `List (List.map (fun id -> `String id) (String_set.elements used)))
    ])
  with Error (path, message) -> Error (path ^ ": " ^ message)
