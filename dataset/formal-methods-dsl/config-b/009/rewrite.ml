type term = Var of string | App of string * term list

type rule = { lhs : term; rhs : term }
type program = { rules : rule list; start : term }

type error =
  | Syntax_error of { offset : int; message : string }
  | Duplicate_symbol of { offset : int; name : string }
  | Unknown_symbol of { offset : int; name : string }
  | Arity_mismatch of { offset : int; name : string; expected : int; actual : int }
  | Invalid_rule of { offset : int; message : string }
  | Variable_in_start of { offset : int; name : string }
  | Negative_step_limit of int

type step = { rule_index : int; position : int list; result : term }
type stop_reason = Normal_form | Cycle of int | Step_limit
type report = { initial : term; steps : step list; final : term; reason : stop_reason }

let rec string_of_term = function
  | Var name -> "?" ^ name
  | App (name, []) -> name
  | App (name, args) ->
      name ^ "(" ^ String.concat "," (List.map string_of_term args) ^ ")"

let string_of_error = function
  | Syntax_error { offset; message } -> Printf.sprintf "Syntax error at offset %d: %s" offset message
  | Duplicate_symbol { offset; name } -> Printf.sprintf "Duplicate symbol at offset %d: %s" offset name
  | Unknown_symbol { offset; name } -> Printf.sprintf "Unknown symbol at offset %d: %s" offset name
  | Arity_mismatch { offset; name; expected; actual } ->
      Printf.sprintf "Arity mismatch at offset %d: %s expects %d argument(s), got %d" offset name expected actual
  | Invalid_rule { offset; message } -> Printf.sprintf "Invalid rule at offset %d: %s" offset message
  | Variable_in_start { offset; name } -> Printf.sprintf "Variable in start term at offset %d: ?%s" offset name
  | Negative_step_limit n -> Printf.sprintf "Negative step limit: %d" n

exception Parse_error of error

type parser = { text : string; mutable pos : int; symbols : (string, int) Hashtbl.t }

let length p = String.length p.text
let syntax p message = raise (Parse_error (Syntax_error { offset = p.pos; message }))
let is_lower c = c >= 'a' && c <= 'z'
let is_digit c = c >= '0' && c <= '9'
let is_name_char c = is_lower c || is_digit c || c = '_'
let is_space = function ' ' | '\t' | '\n' | '\r' | '\012' -> true | _ -> false

let skip p =
  while p.pos < length p && is_space p.text.[p.pos] do
    p.pos <- p.pos + 1
  done

let peek p = skip p; if p.pos < length p then Some p.text.[p.pos] else None

let character p c =
  match peek p with
  | Some x when x = c -> p.pos <- p.pos + 1
  | _ -> syntax p (Printf.sprintf "expected '%c'" c)

let name p =
  skip p;
  let offset = p.pos in
  if p.pos >= length p || not (is_lower p.text.[p.pos]) then syntax p "expected a name";
  p.pos <- p.pos + 1;
  while p.pos < length p && is_name_char p.text.[p.pos] do p.pos <- p.pos + 1 done;
  (String.sub p.text offset (p.pos - offset), offset)

let ordinary_name p =
  let n, offset = name p in
  if n = "symbol" || n = "rule" || n = "start" then
    raise (Parse_error (Syntax_error { offset; message = "reserved word cannot be used as a name" }));
  (n, offset)

let natural p =
  skip p;
  let offset = p.pos in
  while p.pos < length p && is_digit p.text.[p.pos] do p.pos <- p.pos + 1 done;
  if p.pos = offset then syntax p "expected a nonnegative integer";
  match int_of_string_opt (String.sub p.text offset (p.pos - offset)) with
  | Some n when n >= 0 -> n
  | _ -> raise (Parse_error (Syntax_error { offset; message = "integer is too large" }))

let arrow p =
  skip p;
  if p.pos + 1 < length p && p.text.[p.pos] = '-' && p.text.[p.pos + 1] = '>' then
    p.pos <- p.pos + 2
  else syntax p "expected '->'"

(* Variable occurrences retain their offsets until semantic checks are complete. *)
type located_term = LVar of string * int | LApp of string * int * located_term list

let rec parse_term p =
  match peek p with
  | Some '?' ->
      let offset = p.pos in
      p.pos <- p.pos + 1;
      (* A variable name is contiguous with its question mark. *)
      if p.pos >= length p || not (is_lower p.text.[p.pos]) then syntax p "expected a variable name immediately after '?'";
      let n, _ = ordinary_name p in
      LVar (n, offset)
  | _ ->
      let n, offset = ordinary_name p in
      let expected = match Hashtbl.find_opt p.symbols n with
        | Some arity -> arity
        | None -> raise (Parse_error (Unknown_symbol { offset; name = n })) in
      let args = match peek p with
        | Some '(' ->
            character p '(';
            if peek p = Some ')' then (character p ')'; [])
            else
              let rec arguments acc =
                let t = parse_term p in
                match peek p with
                | Some ',' -> character p ','; arguments (t :: acc)
                | Some ')' -> character p ')'; List.rev (t :: acc)
                | _ -> syntax p "expected ',' or ')'"
              in arguments []
        | _ -> [] in
      let actual = List.length args in
      if actual <> expected then
        raise (Parse_error (Arity_mismatch { offset; name = n; expected; actual }));
      LApp (n, offset, args)

let rec unlocate = function
  | LVar (n, _) -> Var n
  | LApp (n, _, args) -> App (n, List.map unlocate args)

let rec variables t acc = match t with
  | LVar (n, _) -> if List.mem n acc then acc else n :: acc
  | LApp (_, _, args) -> List.fold_left (fun a x -> variables x a) acc args

let rec check_rhs allowed = function
  | LVar (n, offset) ->
      if not (List.mem n allowed) then
        raise (Parse_error (Invalid_rule { offset; message = "right-hand variable ?" ^ n ^ " does not occur on the left" }))
  | LApp (_, _, args) -> List.iter (check_rhs allowed) args

let rec check_ground = function
  | LVar (name, offset) -> raise (Parse_error (Variable_in_start { offset; name }))
  | LApp (_, _, args) -> List.iter check_ground args

let parse text =
  let p = { text; pos = 0; symbols = Hashtbl.create 32 } in
  try
    let rec declarations phase rules =
      match peek p with
      | None -> syntax p "expected start directive"
      | Some _ ->
          let keyword, offset = name p in
          match keyword with
          | "symbol" ->
              if phase then raise (Parse_error (Syntax_error { offset; message = "symbol declarations must precede rules" }));
              let n, n_offset = ordinary_name p in
              character p '/';
              let arity = natural p in
              character p ';';
              if Hashtbl.mem p.symbols n then raise (Parse_error (Duplicate_symbol { offset = n_offset; name = n }));
              Hashtbl.add p.symbols n arity;
              declarations false rules
          | "rule" ->
              let lhs = parse_term p in
              (match lhs with LVar (_, off) -> raise (Parse_error (Invalid_rule { offset = off; message = "left-hand side must have a symbol at its root" })) | LApp _ -> ());
              arrow p;
              let rhs = parse_term p in
              character p ';';
              check_rhs (variables lhs []) rhs;
              declarations true ({ lhs = unlocate lhs; rhs = unlocate rhs } :: rules)
          | "start" ->
              let start = parse_term p in
              character p ';';
              check_ground start;
              (match peek p with None -> () | Some _ -> syntax p "unexpected text after start directive");
              { rules = List.rev rules; start = unlocate start }
          | _ -> raise (Parse_error (Syntax_error { offset; message = "expected symbol, rule, or start" }))
    in
    Ok (declarations false [])
  with Parse_error e -> Error e

let rec match_term bindings pattern subject =
  match pattern, subject with
  | Var name, _ ->
      (match List.assoc_opt name bindings with
       | None -> Some ((name, subject) :: bindings)
       | Some previous -> if previous = subject then Some bindings else None)
  | App (name, patterns), App (other, subjects) when name = other ->
      let rec match_args env ps ss = match ps, ss with
        | [], [] -> Some env
        | p :: pt, s :: st ->
            (match match_term env p s with None -> None | Some env' -> match_args env' pt st)
        | _ -> None
      in match_args bindings patterns subjects
  | _ -> None

let rec substitute bindings = function
  | Var name -> List.assoc name bindings
  | App (name, args) -> App (name, List.map (substitute bindings) args)

let find_rewrite rules term =
  let rec visit position current =
    let rec try_rules index = function
      | [] -> try_children position current
      | rule :: rest ->
          (match match_term [] rule.lhs current with
           | Some bindings -> Some (index, List.rev position, substitute bindings rule.rhs)
           | None -> try_rules (index + 1) rest)
    and try_children position = function
      | Var _ -> None
      | App (name, args) ->
          let rec scan index prefix = function
            | [] -> None
            | child :: rest ->
                (match visit (index :: position) child with
                 | None -> scan (index + 1) (child :: prefix) rest
                 | Some (rule_index, path, replacement) ->
                     Some (rule_index, path, App (name, List.rev_append prefix (replacement :: rest))))
          in scan 0 [] args
    in try_rules 0 rules
  in visit [] term

let run program ~max_steps =
  if max_steps < 0 then Error (Negative_step_limit max_steps)
  else
    let seen = Hashtbl.create 128 in
    Hashtbl.add seen program.start 0;
    let rec loop current count steps =
      match find_rewrite program.rules current with
      | None -> { initial = program.start; steps = List.rev steps; final = current; reason = Normal_form }
      | Some (rule_index, position, result) ->
          if count >= max_steps then
            { initial = program.start; steps = List.rev steps; final = current; reason = Step_limit }
          else
            let count' = count + 1 in
            let steps' = { rule_index; position; result } :: steps in
            match Hashtbl.find_opt seen result with
            | Some previous ->
                { initial = program.start; steps = List.rev steps'; final = result; reason = Cycle previous }
            | None ->
                Hashtbl.add seen result count';
                loop result count' steps'
    in Ok (loop program.start 0 [])
