open Infix_parser

let operators = [
  { symbol = "+"; precedence = 10; associativity = Left };
  { symbol = "^"; precedence = 20; associativity = Right };
  { symbol = "<"; precedence = 5; associativity = Nonassoc };
]

let rec show_ast (tree : ast) =
  let body =
    match tree.node with
    | Integer value -> Printf.sprintf "Integer(%S)" value
    | Identifier name -> Printf.sprintf "Identifier(%S)" name
    | Binary { operator; left; right } ->
        Printf.sprintf "Binary(%S, %s, %s)"
          operator (show_ast left) (show_ast right)
  in
  Printf.sprintf "%s@[%d,%d)" body tree.span.start tree.span.stop

let run text =
  Printf.printf "Input: %s\n" text;
  match parse operators text with
  | Ok tree -> Printf.printf "AST: %s\n\n" (show_ast tree)
  | Error error ->
      let location =
        match error.span with
        | None -> "configurazione"
        | Some span -> Printf.sprintf "[%d,%d)" span.start span.stop
      in
      Printf.printf "Errore %s: %s\n\n" location error.description

let () =
  run "a + b + c";
  run "a ^ b ^ c";
  run "(a + b) ^ c < d";
  run "a < b < c"
