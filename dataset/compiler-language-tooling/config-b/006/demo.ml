open Layout_lexer

let describe = function
  | WORD value -> Printf.sprintf "WORD(%S)" value
  | INT value -> Printf.sprintf "INT(%S)" value
  | COLON -> "COLON"
  | NEWLINE -> "NEWLINE"
  | INDENT -> "INDENT"
  | DEDENT -> "DEDENT"
  | EOF -> "EOF"

let () =
  let source = "root:\n  # commento\n  child 42\nend\n" in
  match lex source with
  | Ok tokens ->
      List.iter
        (fun (token : token) ->
          Printf.printf "%d:%d %s\n" token.position.line
            token.position.column (describe token.kind))
        tokens
  | Error error ->
      Printf.eprintf "%d:%d: %s\n" error.position.line
        error.position.column error.message;
      exit 1
