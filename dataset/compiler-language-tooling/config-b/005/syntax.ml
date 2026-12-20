open Compiler_types

type expression =
  | Integer of string
  | Boolean of bool
  | Local of string
  | Qualified of string * string
  | Plus of expression * expression
  | Equal of expression * expression

type declaration = {
  line : int;
  name : string;
  annotation : typ;
  exported : bool;
  expression : expression;
}

type parsed = {
  imports : (string * int) list;
  declarations : declaration list;
  diagnostics : diagnostic list;
}

type token =
  | Import | Export | Let | Int_type | Bool_type
  | True | False
  | Ident of string | Number of string
  | Colon | Assign | Plus_token | Equal_token | Dot | Left | Right | End

exception Parse_error of string

let fail message = raise (Parse_error message)
let letter = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false
let digit = function '0' .. '9' -> true | _ -> false
let ident_char c = letter c || digit c

let keyword = function
  | "import" -> Import | "export" -> Export | "let" -> Let
  | "int" -> Int_type | "bool" -> Bool_type
  | "true" -> True | "false" -> False
  | s -> Ident s

let lex text =
  let length = String.length text in
  let rec finish predicate i =
    if i < length && predicate text.[i] then finish predicate (i + 1)
    else i
  in
  let rec loop i acc =
    if i = length then List.rev (End :: acc)
    else
      match text.[i] with
      | ' ' | '\t' | '\r' -> loop (i + 1) acc
      | ':' -> loop (i + 1) (Colon :: acc)
      | '+' -> loop (i + 1) (Plus_token :: acc)
      | '.' -> loop (i + 1) (Dot :: acc)
      | '(' -> loop (i + 1) (Left :: acc)
      | ')' -> loop (i + 1) (Right :: acc)
      | '=' when i + 1 < length && text.[i + 1] = '=' ->
          loop (i + 2) (Equal_token :: acc)
      | '=' -> loop (i + 1) (Assign :: acc)
      | c when letter c ->
          let j = finish ident_char (i + 1) in
          loop j (keyword (String.sub text i (j - i)) :: acc)
      | c when digit c ->
          let j = finish digit (i + 1) in
          loop j (Number (String.sub text i (j - i)) :: acc)
      | c -> fail (Printf.sprintf "unexpected character %C" c)
  in
  loop 0 []

type stream = { mutable tokens : token list }
let peek s = match s.tokens with t :: _ -> t | [] -> End
let take s =
  match s.tokens with
  | t :: rest -> s.tokens <- rest; t
  | [] -> End
let expect s token message = if take s <> token then fail message
let identifier s =
  match take s with Ident name -> name | _ -> fail "expected identifier"

let rec expression s =
  let first = addition s in
  let rec tail left =
    match peek s with
    | Equal_token -> ignore (take s); tail (Equal (left, addition s))
    | _ -> left
  in
  tail first
and addition s =
  let first = atom s in
  let rec tail left =
    match peek s with
    | Plus_token -> ignore (take s); tail (Plus (left, atom s))
    | _ -> left
  in
  tail first
and atom s =
  match take s with
  | Number n -> Integer n
  | True -> Boolean true
  | False -> Boolean false
  | Ident name ->
      if peek s = Dot then (
        ignore (take s);
        Qualified (name, identifier s))
      else Local name
  | Left ->
      let e = expression s in
      expect s Right "expected ')'";
      e
  | _ -> fail "expected expression"

type source_line = Blank | Import_line of string | Declaration_line of declaration

let parse_line line text =
  let s = { tokens = lex text } in
  let result =
    match peek s with
    | End -> Blank
    | Import -> ignore (take s); Import_line (identifier s)
    | _ ->
        let exported =
          if peek s = Export then (ignore (take s); true) else false
        in
        expect s Let "expected 'import' or '[export] let'";
        let name = identifier s in
        expect s Colon "expected ':'";
        let annotation =
          match take s with
          | Int_type -> Int | Bool_type -> Bool
          | _ -> fail "expected type int or bool"
        in
        expect s Assign "expected '='";
        let expression = expression s in
        Declaration_line { line; name; annotation; exported; expression }
  in
  expect s End "unexpected trailing tokens";
  result

let parse module_name text =
  let imports = ref [] and declarations = ref [] and diagnostics = ref [] in
  let imported = ref Name_set.empty and locals = ref Name_set.empty in
  let seen_declaration = ref false in
  let error line message =
    diagnostics := diagnostic module_name line message :: !diagnostics
  in
  String.split_on_char '\n' text
  |> List.iteri (fun index text ->
         let line = index + 1 in
         (* Even a malformed declaration ends the import section. *)
         let trimmed = String.trim text in
         if trimmed <> "" then (
           let begins_import =
             try match lex text with Import :: _ -> true | _ -> false
             with Parse_error _ -> false
           in
           if not begins_import then seen_declaration := true;
           try
             match parse_line line text with
             | Blank -> ()
             | Import_line name ->
                 if !seen_declaration then
                   error line "imports must precede declarations";
                 if Name_set.mem name !imported then
                   error line ("duplicate import: " ^ name)
                 else (
                   imported := Name_set.add name !imported;
                   imports := (name, line) :: !imports)
             | Declaration_line declaration ->
                 if Name_set.mem declaration.name !locals then
                   error line ("duplicate local name: " ^ declaration.name);
                 locals := Name_set.add declaration.name !locals;
                 declarations := declaration :: !declarations
           with Parse_error message -> error line message));
  { imports = List.rev !imports;
    declarations = List.rev !declarations;
    diagnostics = List.rev !diagnostics }
