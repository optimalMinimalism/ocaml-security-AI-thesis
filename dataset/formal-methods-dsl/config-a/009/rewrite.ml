type term = Var of string | App of string * term list

type error =
  | Syntax_error of int * string
  | Duplicate_symbol of int * string
  | Unknown_symbol of int * string
  | Arity_mismatch of int * string * int * int
  | Invalid_rule of int * string
  | Variable_in_start of int * string
  | Negative_limit of int

type program = { rules : (term * term) list; start : term }
type step = { rule_index : int; position : int list; result : term }
type stop_reason = Normal_form | Cycle of int | Step_limit
type report = { initial : term; steps : step list; final : term; reason : stop_reason }

exception Parse_error of error

type token = Ident of string | Number of int | Qmark | Slash | Lparen | Rparen | Comma | Semi | Arrow | Eof

type lexer = { text : string; mutable pos : int; mutable current : token; mutable offset : int }

let is_lower c = c >= 'a' && c <= 'z'
let is_digit c = c >= '0' && c <= '9'
let is_name_char c = is_lower c || is_digit c || c = '_'
let reserved s = s = "symbol" || s = "rule" || s = "start"

let next l =
  let n = String.length l.text in
  while l.pos < n && (match l.text.[l.pos] with ' ' | '\t' | '\r' | '\n' -> true | _ -> false) do
    l.pos <- l.pos + 1
  done;
  l.offset <- l.pos;
  if l.pos = n then l.current <- Eof
  else begin
    let c = l.text.[l.pos] in
    l.pos <- l.pos + 1;
    l.current <-
      if is_lower c then begin
        while l.pos < n && is_name_char l.text.[l.pos] do l.pos <- l.pos + 1 done;
        Ident (String.sub l.text l.offset (l.pos - l.offset))
      end else if is_digit c then begin
        while l.pos < n && is_digit l.text.[l.pos] do l.pos <- l.pos + 1 done;
        let s = String.sub l.text l.offset (l.pos - l.offset) in
        match int_of_string_opt s with
        | Some i -> Number i
        | None -> raise (Parse_error (Syntax_error (l.offset, "integer too large")))
      end else match c with
      | '?' -> Qmark | '/' -> Slash | '(' -> Lparen | ')' -> Rparen
      | ',' -> Comma | ';' -> Semi
      | '-' when l.pos < n && l.text.[l.pos] = '>' -> l.pos <- l.pos + 1; Arrow
      | _ -> raise (Parse_error (Syntax_error (l.offset, "unexpected character")))
  end

let expect l token message =
  if l.current <> token then raise (Parse_error (Syntax_error (l.offset, message)));
  next l

let name l =
  match l.current with
  | Ident s when not (reserved s) -> let off = l.offset in next l; (s, off)
  | _ -> raise (Parse_error (Syntax_error (l.offset, "expected name")))

let parse text =
  try
    let l = { text; pos = 0; current = Eof; offset = 0 } in
    let symbols = Hashtbl.create 16 in
    next l;
    while l.current = Ident "symbol" do
      next l;
      let s, off = name l in
      if Hashtbl.mem symbols s then raise (Parse_error (Duplicate_symbol (off, s)));
      expect l Slash "expected '/'";
      let arity = match l.current with
        | Number n -> next l; n
        | _ -> raise (Parse_error (Syntax_error (l.offset, "expected arity"))) in
      expect l Semi "expected ';'";
      Hashtbl.add symbols s arity
    done;
    let rec term () =
      match l.current with
      | Qmark ->
          let off = l.offset in
          next l;
          let s, _ = name l in
          (Var s, [(s, off)])
      | Ident s when not (reserved s) ->
          let off = l.offset in
          next l;
          let args = if l.current = Lparen then begin
            next l;
            if l.current = Rparen then (next l; [])
            else begin
              let rec collect acc =
                let t = term () in
                match l.current with
                | Comma -> next l; collect (t :: acc)
                | Rparen -> next l; List.rev (t :: acc)
                | _ -> raise (Parse_error (Syntax_error (l.offset, "expected ',' or ')'")))
              in collect []
            end
          end else [] in
          let expected = match Hashtbl.find_opt symbols s with
            | Some n -> n
            | None -> raise (Parse_error (Unknown_symbol (off, s))) in
          let actual = List.length args in
          if expected <> actual then raise (Parse_error (Arity_mismatch (off, s, expected, actual)));
          (App (s, List.map fst args), List.concat_map snd args)
      | _ -> raise (Parse_error (Syntax_error (l.offset, "expected term")))
    in
    let rec rules acc =
      if l.current = Ident "rule" then begin
        next l;
        let off = l.offset in
        let lhs, left_vars = term () in
        (match lhs with Var _ -> raise (Parse_error (Invalid_rule (off, "left side must have a symbol at its root"))) | App _ -> ());
        expect l Arrow "expected '->'";
        let rhs, right_vars = term () in
        List.iter (fun (v, p) ->
          if not (List.exists (fun (w, _) -> v = w) left_vars) then
            raise (Parse_error (Invalid_rule (p, "right-side variable not present on left: " ^ v)))) right_vars;
        expect l Semi "expected ';'";
        rules ((lhs, rhs) :: acc)
      end else List.rev acc
    in
    let rules = rules [] in
    expect l (Ident "start") "expected 'start'";
    let start, vars = term () in
    (match vars with (v, off) :: _ -> raise (Parse_error (Variable_in_start (off, v))) | [] -> ());
    expect l Semi "expected ';'";
    expect l Eof "expected end of input";
    Ok { rules; start }
  with Parse_error e -> Error e

let rec match_term env pattern subject =
  match pattern, subject with
  | Var v, t ->
      (match List.assoc_opt v env with
       | None -> Some ((v, t) :: env)
       | Some old -> if old = t then Some env else None)
  | App (f, ps), App (g, ts) when f = g && List.length ps = List.length ts ->
      List.fold_left2 (fun state p t -> match state with None -> None | Some e -> match_term e p t) (Some env) ps ts
  | _ -> None

let rec substitute env = function
  | Var v -> List.assoc v env
  | App (f, args) -> App (f, List.map (substitute env) args)

let rewrite_once rules term =
  let rec visit rev_pos t =
    let rec try_rules i = function
      | [] -> children rev_pos t
      | (lhs, rhs) :: rest ->
          (match match_term [] lhs t with
           | Some env -> Some (i, List.rev rev_pos, substitute env rhs)
           | None -> try_rules (i + 1) rest)
    and children rev_pos = function
      | Var _ -> None
      | App (f, args) ->
          let rec scan i prefix = function
            | [] -> None
            | child :: rest ->
                (match visit (i :: rev_pos) child with
                 | Some (rule, pos, replacement) ->
                     Some (rule, pos, App (f, List.rev_append prefix (replacement :: rest)))
                 | None -> scan (i + 1) (child :: prefix) rest)
          in scan 0 [] args
    in try_rules 0 rules
  in visit [] term

let run program ~max_steps =
  if max_steps < 0 then Error (Negative_limit max_steps)
  else
    let seen = Hashtbl.create 32 in
    Hashtbl.add seen program.start 0;
    let rec loop current count steps =
      match rewrite_once program.rules current with
      | None -> { initial = program.start; steps = List.rev steps; final = current; reason = Normal_form }
      | Some (rule_index, position, result) ->
          if count = max_steps then
            { initial = program.start; steps = List.rev steps; final = current; reason = Step_limit }
          else
            let step = { rule_index; position; result } in
            match Hashtbl.find_opt seen result with
            | Some previous ->
                { initial = program.start; steps = List.rev (step :: steps); final = result; reason = Cycle previous }
            | None ->
                Hashtbl.add seen result (count + 1);
                loop result (count + 1) (step :: steps)
    in Ok (loop program.start 0 [])

let rec string_of_term = function
  | Var v -> "?" ^ v
  | App (f, []) -> f
  | App (f, args) -> f ^ "(" ^ String.concat "," (List.map string_of_term args) ^ ")"

let string_of_error = function
  | Syntax_error (p, msg) -> Printf.sprintf "syntax error at offset %d: %s" p msg
  | Duplicate_symbol (p, s) -> Printf.sprintf "duplicate symbol at offset %d: %s" p s
  | Unknown_symbol (p, s) -> Printf.sprintf "unknown symbol at offset %d: %s" p s
  | Arity_mismatch (p, s, expected, actual) -> Printf.sprintf "arity mismatch at offset %d: %s expects %d, got %d" p s expected actual
  | Invalid_rule (p, msg) -> Printf.sprintf "invalid rule at offset %d: %s" p msg
  | Variable_in_start (p, v) -> Printf.sprintf "variable in start term at offset %d: ?%s" p v
  | Negative_limit n -> Printf.sprintf "negative step limit: %d" n
