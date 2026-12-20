let sample = "root:\n  child:\n    42\n  # commento\n  tail\n"

let string_of_kind = function
  | Layout_lexer.WORD text -> Printf.sprintf "WORD(%S)" text
  | Layout_lexer.INT text -> Printf.sprintf "INT(%S)" text
  | Layout_lexer.COLON -> "COLON"
  | Layout_lexer.NEWLINE -> "NEWLINE"
  | Layout_lexer.INDENT -> "INDENT"
  | Layout_lexer.DEDENT -> "DEDENT"
  | Layout_lexer.EOF -> "EOF"

let () =
  match Layout_lexer.lex sample with
  | Ok tokens ->
      List.iter
        (fun (token : Layout_lexer.token) ->
          Printf.printf "%d:%d %s\n"
            token.position.line token.position.column
            (string_of_kind token.kind))
        tokens
  | Error error ->
      Printf.eprintf "%d:%d: %s\n"
        error.position.line error.position.column error.message;
      exit 1
