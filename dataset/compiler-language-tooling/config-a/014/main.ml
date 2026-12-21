open Infix_parser

let operators = [
  { symbol = "+"; precedence = 10; associativity = Left };
  { symbol = "^"; precedence = 20; associativity = Right };
  { symbol = "<"; precedence = 5; associativity = Nonassoc };
]

let rec show ast =
  let body = match ast.node with
    | Integer s -> "Integer " ^ s
    | Identifier s -> "Identifier " ^ s
    | Binary (op, left, right) ->
        Printf.sprintf "Binary (%s, %s, %s)" op (show left) (show right)
  in
  Printf.sprintf "%s [%d,%d)" body ast.span.start ast.span.stop

let run text =
  match parse operators text with
  | Ok ast -> Printf.printf "%s\n%s\n" text (show ast)
  | Error error ->
      (match error.span with
       | Some span -> Printf.printf "%s\nError [%d,%d): %s\n" text span.start span.stop error.description
       | None -> Printf.printf "Configuration error: %s\n" error.description)

let () =
  run "a + b + c ^ d ^ e";
  run "a < b < c"
