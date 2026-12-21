module Names = Set.Make (String)
module Env = Map.Make (String)

type formula =
  | Atom of string
  | False
  | And of formula * formula
  | Imp of formula * formula

type binding = { formula : formula; global : bool }
type checked = { conclusion : formula; used : Names.t }

exception Invalid of string

let fail path reason = raise (Invalid (path ^ ": " ^ reason))

let rec render = function
  | Atom name -> name
  | False -> "false"
  | And (a, b) -> "(" ^ render a ^ " & " ^ render b ^ ")"
  | Imp (a, b) -> "(" ^ render a ^ " -> " ^ render b ^ ")"

type token = Ident of string | Bottom | Amp | Arrow | Lpar | Rpar | End

let parse_formula path text =
  let length = String.length text in
  let position = ref 0 in
  let start_char = function
    | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
    | _ -> false
  in
  let continue_char = function
    | 'a' .. 'z' | 'A' .. 'Z' | '_' | '0' .. '9' | '\'' -> true
    | _ -> false
  in
  let syntax offset message =
    fail path (Printf.sprintf "formula non valida al carattere %d: %s" offset message)
  in
  let rec next () =
    if !position = length then (End, length)
    else
      let offset = !position in
      match text.[offset] with
      | ' ' | '\t' | '\n' | '\r' -> incr position; next ()
      | '&' -> incr position; (Amp, offset)
      | '(' -> incr position; (Lpar, offset)
      | ')' -> incr position; (Rpar, offset)
      | '-' when offset + 1 < length && text.[offset + 1] = '>' ->
          position := offset + 2; (Arrow, offset)
      | c when start_char c ->
          incr position;
          while !position < length && continue_char text.[!position] do
            incr position
          done;
          let name = String.sub text offset (!position - offset) in
          ((if name = "false" then Bottom else Ident name), offset)
      | _ -> syntax offset "carattere inatteso"
  in
  let current = ref (next ()) in
  let advance () = current := next () in
  let rec implication () =
    let left = conjunction () in
    match fst !current with
    | Arrow -> advance (); let right = implication () in Imp (left, right)
    | _ -> left
  and conjunction () =
    let first = primary () in
    let rec loop left =
      match fst !current with
      | Amp -> advance (); let right = primary () in loop (And (left, right))
      | _ -> left
    in
    loop first
  and primary () =
    match !current with
    | Ident name, _ -> advance (); Atom name
    | Bottom, _ -> advance (); False
    | Lpar, _ ->
        advance ();
        let inner = implication () in
        (match !current with
         | Rpar, _ -> advance (); inner
         | _, offset -> syntax offset "attesa parentesi chiusa")
    | _, offset -> syntax offset "atteso atomo, false o parentesi aperta"
  in
  let formula = implication () in
  match !current with
  | End, _ -> formula
  | _, offset -> syntax offset "token dopo la fine della formula"

let object_fields path = function
  | `Assoc fields ->
      let rec unique seen = function
        | [] -> fields
        | (key, _) :: rest ->
            if Names.mem key seen then
              fail path ("chiave duplicata: " ^ key);
            unique (Names.add key seen) rest
      in
      unique Names.empty fields
  | _ -> fail path "atteso un oggetto JSON"

let field path fields key =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> fail path ("campo mancante: " ^ key)

let string_field path fields key =
  match field path fields key with
  | `String value -> value
  | _ -> fail path ("il campo " ^ key ^ " deve essere una stringa")

let shape path fields expected =
  List.iter
    (fun key -> ignore (field path fields key))
    expected;
  List.iter
    (fun (key, _) ->
      if not (List.mem key expected) then
        fail path ("campo non previsto: " ^ key))
    fields

let formula_field path fields key =
  parse_formula path (string_field path fields key)

let rec check_node env path json =
  let fields = object_fields path json in
  let rule = string_field path fields "rule" in
  let child env key =
    check_node env (path ^ "." ^ key) (field path fields key)
  in
  match rule with
  | "hyp" ->
      shape path fields ["rule"; "id"];
      let id = string_field path fields "id" in
      (match Env.find_opt id env with
       | None -> fail path ("ipotesi non attiva: " ^ id)
       | Some binding ->
           { conclusion = binding.formula;
             used = if binding.global then Names.singleton id else Names.empty })
  | "and_intro" ->
      shape path fields ["rule"; "left"; "right"];
      let left = child env "left" in
      let right = child env "right" in
      { conclusion = And (left.conclusion, right.conclusion);
        used = Names.union left.used right.used }
  | "and_left" | "and_right" ->
      shape path fields ["rule"; "proof"];
      let premise = child env "proof" in
      (match premise.conclusion with
       | And (left, right) ->
           { conclusion = (if rule = "and_left" then left else right);
             used = premise.used }
       | _ -> fail path (rule ^ " richiede una congiunzione"))
  | "imp_intro" ->
      shape path fields ["rule"; "id"; "assumption"; "body"];
      let id = string_field path fields "id" in
      if Env.mem id env then
        fail path ("identificatore gia presente nell'ambiente attivo: " ^ id);
      let assumption = formula_field path fields "assumption" in
      let local_env = Env.add id { formula = assumption; global = false } env in
      let body = child local_env "body" in
      { conclusion = Imp (assumption, body.conclusion); used = body.used }
  | "imp_elim" ->
      shape path fields ["rule"; "fn"; "arg"];
      let fn = child env "fn" in
      let arg = child env "arg" in
      (match fn.conclusion with
       | Imp (antecedent, consequent) ->
           if antecedent <> arg.conclusion then
             fail path
               ("imp_elim: atteso argomento " ^ render antecedent ^
                ", ottenuto " ^ render arg.conclusion);
           { conclusion = consequent; used = Names.union fn.used arg.used }
       | _ -> fail path "imp_elim: fn deve concludere un'implicazione")
  | "false_elim" ->
      shape path fields ["rule"; "proof"; "target"];
      let premise = child env "proof" in
      if premise.conclusion <> False then
        fail path "false_elim richiede una derivazione di false";
      let target = formula_field path fields "target" in
      { conclusion = target; used = premise.used }
  | _ -> fail path ("regola sconosciuta: " ^ rule)

let check json =
  try
    let fields = object_fields "$" json in
    shape "$" fields ["globals"; "proof"];
    let globals = object_fields "$.globals" (field "$" fields "globals") in
    let env =
      List.fold_left
        (fun env (id, value) ->
          let path = "$.globals[" ^ Yojson.Basic.to_string (`String id) ^ "]" in
          let text =
            match value with
            | `String text -> text
            | _ -> fail path "la formula deve essere una stringa"
          in
          let formula = parse_formula path text in
          Env.add id { formula; global = true } env)
        Env.empty globals
    in
    let result = check_node env "$.proof" (field "$" fields "proof") in
    Ok (`Assoc [
      "conclusion", `String (render result.conclusion);
      "used_globals", `List (List.map (fun id -> `String id) (Names.elements result.used))
    ])
  with Invalid message -> Error message
