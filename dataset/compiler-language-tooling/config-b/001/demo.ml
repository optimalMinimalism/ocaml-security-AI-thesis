open Layout_lexer

let example =
  "root:\n  child:\n    leaf 007\n  # commento\n  tail\nend\n"

let string_of_kind = function
  | WORD text -> Printf.sprintf "WORD(%S)" text
  | INT text -> Printf.sprintf "INT(%S)" text
  | COLON -> "COLON"
  | NEWLINE -> "NEWLINE"
  | INDENT -> "INDENT"
  | DEDENT -> "DEDENT"
  | EOF -> "EOF"

let () =
  match lex example with
  | Ok tokens ->
      List.iter
        (fun (token : token) ->
          Printf.printf "%d:%d %s\n"
            token.position.line token.position.column
            (string_of_kind token.kind))
        tokens
  | Error error ->
      Printf.eprintf "%d:%d: %s\n"
        error.position.line error.position.column error.message;
      exit 1
