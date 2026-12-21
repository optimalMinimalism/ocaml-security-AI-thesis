open Infix_parser

let operators = [
  { symbol = "+"; precedence = 10; associativity = Left };
  { symbol = "^"; precedence = 20; associativity = Right };
  { symbol = "<"; precedence = 5; associativity = Nonassoc };
]

let rec show_expr (expr : expression) =
  let body = match expr.node with
    | Integer value -> Printf.sprintf "Integer(%S)" value
    | Identifier name -> Printf.sprintf "Identifier(%S)" name
    | Binary (op, left, right) ->
        Printf.sprintf "Binary(%S, %s, %s)" op (show_expr left) (show_expr right)
  in
  Printf.sprintf "%s[%d,%d)" body expr.span.start expr.span.stop

let show text =
  Printf.printf "Input: %s\n" text;
  match parse operators text with
  | Ok expr -> Printf.printf "AST: %s\n" (show_expr expr)
  | Error error ->
      (match error.span with
       | None -> Printf.printf "Configuration error: %s\n" error.message
       | Some span ->
           Printf.printf "Error [%d,%d): %s\n" span.start span.stop error.message)

let () =
  show "a + b + c ^ d ^ 2";
  show "a < b < c"
