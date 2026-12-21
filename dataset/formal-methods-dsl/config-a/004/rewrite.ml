type term = Var of string | App of string * term list

type program = { rules : (term * term) list; start : term }

type error_kind =
  | Syntax_error of string
  | Duplicate_symbol of string
  | Unknown_symbol of string
  | Arity_mismatch of { symbol : string; expected : int; actual : int }
  | Invalid_rule of string
  | Variable_in_start of string
  | Negative_limit of int

type error = { offset : int option; kind : error_kind }
type step = { rule_index : int; position : int list; result : term }
type stop_reason = Normal_form | Cycle of int | Step_limit
type report = {
  initial : term;
  steps : step list;
  final : term;
  reason : stop_reason;
}

exception Parse_error of error

let fail offset kind = raise (Parse_error { offset = Some offset; kind })
let syntax offset message = fail offset (Syntax_error message)

type token_kind =
  | Name of string | Number of int | Question | Slash
  | Left | Right | Comma | Semi | Arrow | Eof

type token = { kind : token_kind; at : int }
type lexer = { text : string; mutable cursor : int }

let lowercase c = c >= 'a' && c <= 'z'
let digit c = c >= '0' && c <= '9'
let name_char c = lowercase c || digit c || c = '_'
let reserved s = s = "symbol" || s = "rule" || s = "start"

let lex l =
  let length = String.length l.text in
  while l.cursor < length &&
        (match l.text.[l.cursor] with
         | ' ' | '\t' | '\r' | '\n' -> true | _ -> false)
  do l.cursor <- l.cursor + 1 done;
  let at = l.cursor in
  let emit kind = { kind; at } in
  let single kind = l.cursor <- at + 1; emit kind in
  if at = length then emit Eof
  else match l.text.[at] with
    | '?' -> single Question
    | '/' -> single Slash
    | '(' -> single Left
    | ')' -> single Right
    | ',' -> single Comma
    | ';' -> single Semi
    | '-' when at + 1 < length && l.text.[at + 1] = '>' ->
        l.cursor <- at + 2; emit Arrow
    | c when lowercase c ->
        l.cursor <- at + 1;
        while l.cursor < length && name_char l.text.[l.cursor] do
          l.cursor <- l.cursor + 1
        done;
        emit (Name (String.sub l.text at (l.cursor - at)))
    | c when digit c ->
        l.cursor <- at + 1;
        while l.cursor < length && digit l.text.[l.cursor] do
          l.cursor <- l.cursor + 1
        done;
        let s = String.sub l.text at (l.cursor - at) in
        (match int_of_string_opt s with
         | Some n -> emit (Number n)
         | None -> syntax at "Intero fuori dall'intervallo rappresentabile")
    | _ -> syntax at "Carattere inatteso"

type parser = {
  lexer : lexer;
  mutable look : token;
  symbols : (string, int) Hashtbl.t;
}

let advance p = let t = p.look in p.look <- lex p.lexer; t
let expect p kind message =
  if p.look.kind = kind then ignore (advance p)
  else syntax p.look.at message

let identifier p =
  match p.look.kind with
  | Name s when not (reserved s) ->
      let at = p.look.at in ignore (advance p); (s, at)
  | _ -> syntax p.look.at "Atteso un nome non riservato"

type raw = RVar of string * int | RApp of string * raw list * int

let rec term p =
  match p.look.kind with
  | Question ->
      let at = (advance p).at in
      let name, _ = identifier p in
      RVar (name, at)
  | Name s when not (reserved s) ->
      let name, at = identifier p in
      let args =
        if p.look.kind <> Left then []
        else begin
          ignore (advance p);
          if p.look.kind = Right then (ignore (advance p); [])
          else
            let rec arguments acc =
              let arg = term p in
              match p.look.kind with
              | Comma -> ignore (advance p); arguments (arg :: acc)
              | Right -> ignore (advance p); List.rev (arg :: acc)
              | _ -> syntax p.look.at "Atteso ',' oppure ')'"
            in
            arguments []
        end
      in
      (match Hashtbl.find_opt p.symbols name with
       | None -> fail at (Unknown_symbol name)
       | Some expected ->
           let actual = List.length args in
           if actual <> expected then
             fail at (Arity_mismatch { symbol = name; expected; actual }));
      RApp (name, args, at)
  | _ -> syntax p.look.at "Atteso un termine"

let rec erase = function
  | RVar (v, _) -> Var v
  | RApp (f, args, _) -> App (f, List.map erase args)

let rec iter_vars f = function
  | RVar (v, at) -> f v at
  | RApp (_, args, _) -> List.iter (iter_vars f) args

let parse text =
  try
    let lexer = { text; cursor = 0 } in
    let p = { lexer; look = lex lexer; symbols = Hashtbl.create 32 } in
    while p.look.kind = Name "symbol" do
      ignore (advance p);
      let name, at = identifier p in
      if Hashtbl.mem p.symbols name then fail at (Duplicate_symbol name);
      expect p Slash "Atteso '/'";
      let arity = match p.look.kind with
        | Number n -> ignore (advance p); n
        | _ -> syntax p.look.at "Attesa un'arità intera non negativa"
      in
      expect p Semi "Atteso ';'";
      Hashtbl.add p.symbols name arity
    done;
    let rules = ref [] in
    while p.look.kind = Name "rule" do
      ignore (advance p);
      let lhs = term p in
      (match lhs with
       | RVar (_, at) -> fail at (Invalid_rule "Il lato sinistro deve avere un simbolo alla radice")
       | RApp _ -> ());
      expect p Arrow "Atteso '->'";
      let rhs = term p in
      expect p Semi "Atteso ';'";
      let variables = Hashtbl.create 16 in
      iter_vars (fun v _ -> Hashtbl.replace variables v ()) lhs;
      iter_vars (fun v at ->
        if not (Hashtbl.mem variables v) then
          fail at (Invalid_rule ("Variabile destra assente a sinistra: ?" ^ v))) rhs;
      rules := (erase lhs, erase rhs) :: !rules
    done;
    expect p (Name "start") "Attesa una sola direttiva start dopo le regole";
    let start = term p in
    iter_vars (fun v at -> fail at (Variable_in_start v)) start;
    expect p Semi "Atteso ';'";
    expect p Eof "Testo inatteso dopo start";
    Ok { rules = List.rev !rules; start = erase start }
  with Parse_error e -> Error e

let rec match_term bindings pattern subject =
  match pattern, subject with
  | Var v, t ->
      (match List.assoc_opt v bindings with
       | None -> Some ((v, t) :: bindings)
       | Some previous -> if previous = t then Some bindings else None)
  | App (f, ps), App (g, ts) when f = g ->
      match_args bindings ps ts
  | _ -> None
and match_args bindings ps ts =
  match ps, ts with
  | [], [] -> Some bindings
  | p :: ps, t :: ts ->
      (match match_term bindings p t with
       | None -> None
       | Some bindings -> match_args bindings ps ts)
  | _ -> None

let rec substitute bindings = function
  | Var v -> List.assoc v bindings
  | App (f, args) -> App (f, List.map (substitute bindings) args)

let rewrite_once rules subject =
  let rec at_root index = function
    | [] -> None
    | (lhs, rhs) :: rest ->
        (match match_term [] lhs subject with
         | Some bindings -> Some (index, substitute bindings rhs)
         | None -> at_root (index + 1) rest)
  in
  let rec search subject =
    let rec root index = function
      | [] -> None
      | (lhs, rhs) :: rest ->
          (match match_term [] lhs subject with
           | Some bindings -> Some (index, [], substitute bindings rhs)
           | None -> root (index + 1) rest)
    in
    match root 0 rules with
    | Some found -> Some found
    | None ->
        match subject with
        | Var _ -> None
        | App (f, args) ->
            let rec children index before = function
              | [] -> None
              | child :: after ->
                  match search child with
                  | Some (rule_index, position, replacement) ->
                      Some (rule_index, index :: position,
                            App (f, List.rev_append before (replacement :: after)))
                  | None -> children (index + 1) (child :: before) after
            in
            children 0 [] args
  in
  match at_root 0 rules with
  | Some (index, replacement) -> Some (index, [], replacement)
  | None ->
      (* search also checks the root; this preserves the same rule order. *)
      search subject

let run program ~max_steps =
  if max_steps < 0 then
    Error { offset = None; kind = Negative_limit max_steps }
  else
    let seen = Hashtbl.create 128 in
    Hashtbl.add seen program.start 0;
    let finish final steps reason =
      Ok { initial = program.start; steps = List.rev steps; final; reason }
    in
    let rec loop count current steps =
      let previous = if count = 0 then None else Hashtbl.find_opt seen current in
      match previous with
      | Some index -> finish current steps (Cycle index)
      | None ->
          if count > 0 then Hashtbl.add seen current count;
          match rewrite_once program.rules current with
          | None -> finish current steps Normal_form
          | Some _ when count = max_steps -> finish current steps Step_limit
          | Some (rule_index, position, result) ->
              loop (count + 1) result ({ rule_index; position; result } :: steps)
    in
    loop 0 program.start []

let rec string_of_term = function
  | Var v -> "?" ^ v
  | App (f, []) -> f
  | App (f, args) -> f ^ "(" ^ String.concat "," (List.map string_of_term args) ^ ")"

let string_of_error e =
  let message = match e.kind with
    | Syntax_error s -> "Sintassi: " ^ s
    | Duplicate_symbol s -> "Simbolo duplicato: " ^ s
    | Unknown_symbol s -> "Simbolo sconosciuto: " ^ s
    | Arity_mismatch { symbol; expected; actual } ->
        Printf.sprintf "Arità errata per %s: attesa %d, ricevuta %d" symbol expected actual
    | Invalid_rule s -> "Regola non conforme: " ^ s
    | Variable_in_start s -> "Variabile nel termine iniziale: ?" ^ s
    | Negative_limit n -> Printf.sprintf "Limite negativo: %d" n
  in
  match e.offset with
  | None -> message
  | Some at -> Printf.sprintf "Offset %d: %s" at message
