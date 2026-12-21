open Infix_parser

let operators = [
  { symbol = "+"; precedence = 10; associativity = Left };
  { symbol = "^"; precedence = 20; associativity = Right };
  { symbol = "<"; precedence = 5; associativity = Nonassoc };
]

let rec show_expr (expression : expr) =
  let body =
    match expression.node with
    | Integer value -> Printf.sprintf "Integer(%S)" value
    | Identifier name -> Printf.sprintf "Identifier(%S)" name
    | Binary (symbol, lhs, rhs) ->
        Printf.sprintf "Binary(%S, %s, %s)"
          symbol (show_expr lhs) (show_expr rhs)
  in
  Printf.sprintf "%s@[%d,%d)" body
    expression.span.start_offset expression.span.end_offset

let run text =
  Printf.printf "Input: %S\n" text;
  match parse operators text with
  | Ok expression -> Printf.printf "%s\n\n" (show_expr expression)
  | Error error ->
      let kind = match error.kind with
        | Configuration -> "Configurazione"
        | Lexical -> "Lessico"
        | Syntax -> "Sintassi"
      in
      let location = match error.span with
        | None -> "senza intervallo sorgente"
        | Some span ->
            Printf.sprintf "[%d,%d)" span.start_offset span.end_offset
      in
      Printf.printf "Errore %s %s: %s\n\n" kind location error.message

let () =
  run "1+2+3";
  run "2^3^4";
  run "(a<b)<c";
  run "a<b<c"
