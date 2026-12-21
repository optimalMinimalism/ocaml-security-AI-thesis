type term =
  | Var of string
  | App of string * term list

type rule = { lhs : term; rhs : term }
type program = { rules : rule list; start_term : term }

type rule_error =
  | Variable_at_root
  | Unbound_rhs_variable of string

type error =
  | Syntax_error of { offset : int; message : string }
  | Duplicate_symbol of { offset : int; name : string }
  | Unknown_symbol of { offset : int; name : string }
  | Wrong_arity of {
      offset : int;
      name : string;
      expected : int;
      actual : int;
    }
  | Invalid_rule of { offset : int; reason : rule_error }
  | Variable_in_start of { offset : int; name : string }
  | Negative_limit of int

type step = {
  rule_index : int;
  position : int list;
  result_term : term;
}

type stop_reason = Normal_form | Cycle of int | Step_limit

type report = {
  initial : term;
  steps : step list;
  final : term;
  reason : stop_reason;
}

exception Parse_error of error

let syntax offset message =
  raise (Parse_error (Syntax_error { offset; message }))

let is_lower c = c >= 'a' && c <= 'z'
let is_digit c = c >= '0' && c <= '9'
let is_name_char c = is_lower c || is_digit c || c = '_'
let is_reserved = function
  | "symbol" | "rule" | "start" -> true
  | _ -> false

type token_kind =
  | Symbol | Rule | Start
  | Name of string | Variable of string | Integer of int
  | Slash | Semicolon | Lparen | Rparen | Comma | Arrow | Eof

type token = { kind : token_kind; offset : int }
type lexer = { text : string; mutable cursor : int }

let next_token lexer =
  let text = lexer.text in
  let length = String.length text in
  while lexer.cursor < length &&
        (match text.[lexer.cursor] with
         | ' ' | '\t' | '\r' | '\n' -> true
         | _ -> false)
  do incr_cursor lexer done

and incr_cursor lexer = lexer.cursor <- lexer.cursor + 1
